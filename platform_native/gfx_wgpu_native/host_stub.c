// What the native host needs from C: window handles, files and audio.
// Drawing is MoonBit (renderer.mbt).
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <moonbit.h>

#if defined(_WIN32)
#define GLFW_EXPOSE_NATIVE_WIN32
#elif defined(__APPLE__)
#define GLFW_EXPOSE_NATIVE_COCOA
#include <objc/message.h>
#elif defined(__linux__)
#define GLFW_EXPOSE_NATIVE_X11
#endif
#if __has_include("../../../assets/vendor/glfw/include/GLFW/glfw3.h")
#include "../../../assets/vendor/glfw/include/GLFW/glfw3.h"
#include "../../../assets/vendor/glfw/include/GLFW/glfw3native.h"
#elif __has_include("../../assets/vendor/glfw/include/GLFW/glfw3.h")
#include "../../assets/vendor/glfw/include/GLFW/glfw3.h"
#include "../../assets/vendor/glfw/include/GLFW/glfw3native.h"
#elif __has_include("/opt/homebrew/include/GLFW/glfw3.h")
#include "/opt/homebrew/include/GLFW/glfw3.h"
#include "/opt/homebrew/include/GLFW/glfw3native.h"
#elif __has_include("/usr/local/include/GLFW/glfw3.h")
#include "/usr/local/include/GLFW/glfw3.h"
#include "/usr/local/include/GLFW/glfw3native.h"
#elif __has_include(<GLFW/glfw3.h>)
#include <GLFW/glfw3.h>
#include <GLFW/glfw3native.h>
#else
#error "GLFW headers not found. Install glfw: brew install glfw (macOS), apt install libglfw3-dev (Linux)."
#endif

// Arrays do not move while they are referenced.
uint64_t kagura_address(void *object) { return (uint64_t)(uintptr_t)object; }

// How many references a MoonBit object has, not counting the one passed here.
int32_t kagura_owners(void *object) {
  return Moonbit_rc_count(Moonbit_object_header(object));
}

// The same for arrays of indices: the generated C declares each function with
// one array type.
uint64_t kagura_index_address(void *object) { return kagura_address(object); }
int32_t kagura_index_owners(void *object) { return kagura_owners(object); }

// Numbers as the bytes they are stored in, without a copy: the caller's
// reference is handed back.
void *kagura_float_bytes(void *data) { return data; }
void *kagura_int_bytes(void *data) { return data; }

// Which keys and buttons went down since they were last taken. glfwGetKey tells
// only what is down now.
static unsigned char pressed_keys[GLFW_KEY_LAST + 1];
static unsigned char pressed_buttons[GLFW_MOUSE_BUTTON_LAST + 1];
static GLFWkeyfun previous_key_callback;
static GLFWmousebuttonfun previous_button_callback;

void kagura_note_key(GLFWwindow *window, int key, int scancode, int action,
                     int mods) {
  if (action == GLFW_PRESS && key >= 0 && key <= GLFW_KEY_LAST) {
    pressed_keys[key] = 1;
  }
  if (previous_key_callback != NULL) {
    previous_key_callback(window, key, scancode, action, mods);
  }
}

void kagura_note_button(GLFWwindow *window, int button, int action, int mods) {
  if (action == GLFW_PRESS && button >= 0 && button <= GLFW_MOUSE_BUTTON_LAST) {
    pressed_buttons[button] = 1;
  }
  if (previous_button_callback != NULL) {
    previous_button_callback(window, button, action, mods);
  }
}

void kagura_watch_presses(GLFWwindow *window) {
  memset(pressed_keys, 0, sizeof pressed_keys);
  memset(pressed_buttons, 0, sizeof pressed_buttons);
  previous_key_callback = glfwSetKeyCallback(window, kagura_note_key);
  previous_button_callback =
      glfwSetMouseButtonCallback(window, kagura_note_button);
}

// The next one from `first` on, or -1. It is taken out.
static int32_t take_press(unsigned char *pressed, int32_t count, int32_t first) {
  for (int32_t i = first; i < count; i++) {
    if (pressed[i]) {
      pressed[i] = 0;
      return i;
    }
  }
  return -1;
}

int32_t kagura_take_key(int32_t first) {
  return take_press(pressed_keys, GLFW_KEY_LAST + 1, first);
}

int32_t kagura_take_button(int32_t first) {
  return take_press(pressed_buttons, GLFW_MOUSE_BUTTON_LAST + 1, first);
}

int32_t kagura_window_is_missing(GLFWwindow *window) { return window == NULL; }

void *kagura_window_display(void) {
#if defined(_WIN32)
  return GetModuleHandleW(NULL);
#elif defined(__linux__)
  return glfwGetX11Display();
#else
  return NULL;
#endif
}

void *kagura_window_pointer(GLFWwindow *window) {
#if defined(_WIN32)
  return glfwGetWin32Window(window);
#elif defined(__APPLE__)
  // The NSView that wgpu attaches its Metal layer to.
  return ((void *(*)(void *, SEL))objc_msgSend)(
      (void *)glfwGetCocoaWindow(window), sel_registerName("contentView"));
#else
  (void)window;
  return NULL;
#endif
}

uint64_t kagura_window_id(GLFWwindow *window) {
#if defined(__linux__)
  return (uint64_t)glfwGetX11Window(window);
#else
  (void)window;
  return 0;
#endif
}

// ---------------------------------------------------------------------------
// Generic file I/O
// ---------------------------------------------------------------------------
static uint8_t *g_file_buffer = NULL;
static int32_t  g_file_buffer_size = 0;

int32_t moonbit_read_file_all(const uint8_t *path_ptr, int32_t path_len) {
  if (g_file_buffer) {
    free(g_file_buffer);
    g_file_buffer = NULL;
    g_file_buffer_size = 0;
  }
  if (!path_ptr || path_len <= 0) return -1;

  char path[4096];
  int32_t copy_len = path_len < 4095 ? path_len : 4095;
  memcpy(path, path_ptr, copy_len);
  path[copy_len] = '\0';

  FILE *fp = fopen(path, "rb");
  if (!fp) return -1;

  fseek(fp, 0, SEEK_END);
  long file_size = ftell(fp);
  fseek(fp, 0, SEEK_SET);

  if (file_size < 0 || file_size > 256 * 1024 * 1024) {
    fclose(fp);
    return -1;
  }

  g_file_buffer = (uint8_t *)malloc(file_size);
  if (!g_file_buffer) {
    fclose(fp);
    return -1;
  }

  size_t read = fread(g_file_buffer, 1, file_size, fp);
  fclose(fp);

  if ((long)read != file_size) {
    free(g_file_buffer);
    g_file_buffer = NULL;
    return -1;
  }

  g_file_buffer_size = (int32_t)file_size;
  return g_file_buffer_size;
}

int32_t moonbit_write_file_all(
    const uint8_t *path_ptr,
    int32_t path_len,
    const uint8_t *data_ptr,
    int32_t data_len
) {
  if (!path_ptr || path_len <= 0 || !data_ptr || data_len < 0) return -1;

  char path[4096];
  int32_t copy_len = path_len < 4095 ? path_len : 4095;
  memcpy(path, path_ptr, copy_len);
  path[copy_len] = '\0';

  FILE *fp = fopen(path, "wb");
  if (!fp) return -1;

  size_t wrote = fwrite(data_ptr, 1, (size_t)data_len, fp);
  fclose(fp);
  return wrote == (size_t)data_len ? 0 : -1;
}

int32_t moonbit_file_buf_byte_at(int32_t offset) {
  if (!g_file_buffer || offset < 0 || offset >= g_file_buffer_size) {
    return 0;
  }
  return (int32_t)g_file_buffer[offset];
}

void moonbit_file_buf_release(void) {
  if (g_file_buffer) {
    free(g_file_buffer);
    g_file_buffer = NULL;
    g_file_buffer_size = 0;
  }
}

// ---------------------------------------------------------------------------
// Font file I/O (legacy)
// ---------------------------------------------------------------------------
static uint8_t *g_font_file_buffer = NULL;
static int32_t  g_font_file_size   = 0;

int32_t moonbit_load_font_file(const uint8_t *path_ptr, int32_t path_len) {
  if (g_font_file_buffer) {
    free(g_font_file_buffer);
    g_font_file_buffer = NULL;
    g_font_file_size = 0;
  }
  if (!path_ptr || path_len <= 0) return -1;

  char path[4096];
  int32_t copy_len = path_len < 4095 ? path_len : 4095;
  memcpy(path, path_ptr, copy_len);
  path[copy_len] = '\0';

  FILE *fp = fopen(path, "rb");
  if (!fp) return -1;

  fseek(fp, 0, SEEK_END);
  long file_size = ftell(fp);
  fseek(fp, 0, SEEK_SET);

  if (file_size <= 0 || file_size > 64 * 1024 * 1024) {
    fclose(fp);
    return -1;
  }

  g_font_file_buffer = (uint8_t *)malloc(file_size);
  if (!g_font_file_buffer) {
    fclose(fp);
    return -1;
  }

  size_t read = fread(g_font_file_buffer, 1, file_size, fp);
  fclose(fp);

  if ((long)read != file_size) {
    free(g_font_file_buffer);
    g_font_file_buffer = NULL;
    return -1;
  }

  g_font_file_size = (int32_t)file_size;
  return g_font_file_size;
}

int32_t moonbit_font_file_byte_at(int32_t offset) {
  if (!g_font_file_buffer || offset < 0 || offset >= g_font_file_size) {
    return 0;
  }
  return (int32_t)g_font_file_buffer[offset];
}

void moonbit_font_file_release(void) {
  if (g_font_file_buffer) {
    free(g_font_file_buffer);
    g_font_file_buffer = NULL;
    g_font_file_size = 0;
  }
}

// ---------------------------------------------------------------------------
// Native Audio Backend (miniaudio)
// ---------------------------------------------------------------------------

#define MA_NO_DECODING
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_NODE_GRAPH
#define MA_NO_ENGINE
#define MINIAUDIO_IMPLEMENTATION
#if __has_include("../../../deps/miniaudio/miniaudio.h")
#include "../../../deps/miniaudio/miniaudio.h"
#elif __has_include("../../deps/miniaudio/miniaudio.h")
#include "../../deps/miniaudio/miniaudio.h"
#elif __has_include(<miniaudio.h>)
#include <miniaudio.h>
#else
#error "miniaudio.h not found. download: curl -fsSL https://raw.githubusercontent.com/mackron/miniaudio/master/miniaudio.h -o deps/miniaudio/miniaudio.h"
#endif

#define AUDIO_RING_SIZE 32768
static float g_audio_ring[AUDIO_RING_SIZE * 2]; // stereo
static volatile int32_t g_audio_write_pos = 0;
static volatile int32_t g_audio_read_pos = 0;
static ma_device g_audio_device;
static int32_t g_audio_initialized = 0;
static int32_t g_audio_channels = 2;

static void audio_data_callback(ma_device* pDevice, void* pOutput, const void* pInput, ma_uint32 frameCount) {
    (void)pDevice;
    (void)pInput;
    float* out = (float*)pOutput;
    int32_t channels = g_audio_channels;
    int32_t ring_capacity = AUDIO_RING_SIZE;

    for (ma_uint32 i = 0; i < frameCount; i++) {
        int32_t rp = g_audio_read_pos;
        int32_t wp = g_audio_write_pos;
        int32_t available = wp - rp;
        if (available < 0) available += ring_capacity;

        if (available > 0) {
            int32_t idx = (rp % ring_capacity) * channels;
            for (int32_t ch = 0; ch < channels; ch++) {
                out[i * channels + ch] = g_audio_ring[idx + ch];
            }
            g_audio_read_pos = (rp + 1) % ring_capacity;
        } else {
            for (int32_t ch = 0; ch < channels; ch++) {
                out[i * channels + ch] = 0.0f;
            }
        }
    }
}

int32_t moonbit_audio_try_initialize(int32_t sample_rate, int32_t channels) {
    if (g_audio_initialized) return 1;
    if (channels < 1) channels = 1;
    if (channels > 2) channels = 2;
    g_audio_channels = channels;

    // Clear ring buffer
    memset(g_audio_ring, 0, sizeof(g_audio_ring));
    g_audio_write_pos = 0;
    g_audio_read_pos = 0;

    ma_device_config config = ma_device_config_init(ma_device_type_playback);
    config.playback.format   = ma_format_f32;
    config.playback.channels = (ma_uint32)channels;
    config.sampleRate        = (ma_uint32)sample_rate;
    config.dataCallback      = audio_data_callback;
    config.pUserData         = NULL;

    if (ma_device_init(NULL, &config, &g_audio_device) != MA_SUCCESS) {
        return 0;
    }
    if (ma_device_start(&g_audio_device) != MA_SUCCESS) {
        ma_device_uninit(&g_audio_device);
        return 0;
    }
    g_audio_initialized = 1;
    return 1;
}

void moonbit_audio_write_sample(int32_t pos, int32_t channel, float value) {
    if (pos < 0 || pos >= AUDIO_RING_SIZE) return;
    if (channel < 0 || channel >= g_audio_channels) return;
    g_audio_ring[pos * g_audio_channels + channel] = value;
}

int32_t moonbit_audio_get_write_pos(void) {
    return g_audio_write_pos;
}

void moonbit_audio_advance_write(int32_t frames) {
    if (frames <= 0) return;
    g_audio_write_pos = (g_audio_write_pos + frames) % AUDIO_RING_SIZE;
}

int32_t moonbit_audio_is_initialized(void) {
    return g_audio_initialized ? 1 : 0;
}

void moonbit_audio_suspend(void) {
    if (g_audio_initialized) {
        ma_device_stop(&g_audio_device);
    }
}

void moonbit_audio_resume(void) {
    if (g_audio_initialized) {
        ma_device_start(&g_audio_device);
    }
}

void moonbit_audio_close(void) {
    if (g_audio_initialized) {
        ma_device_uninit(&g_audio_device);
        g_audio_initialized = 0;
        g_audio_write_pos = 0;
        g_audio_read_pos = 0;
    }
}

double moonbit_audio_output_latency(void) {
    // Estimate latency from ring buffer fill level
    if (!g_audio_initialized) return 0.0;
    int32_t wp = g_audio_write_pos;
    int32_t rp = g_audio_read_pos;
    int32_t buffered = wp - rp;
    if (buffered < 0) buffered += AUDIO_RING_SIZE;
    double sr = (double)g_audio_device.sampleRate;
    if (sr <= 0.0) return 0.0;
    return (double)buffered / sr;
}

// ---------------------------------------------------------------------------
// Bind groups
// ---------------------------------------------------------------------------
// wgpu_mbt can only describe bind groups with one or two fixed entries, but a
// 3D shader has a uniform buffer and several textures in one group. These are
// the descriptors of its webgpu.h (wgpu-native v29), whose directory is not on
// our include path.
typedef struct {
  void *next;
  uint32_t binding;
  void *buffer;
  uint64_t offset;
  uint64_t size;
  void *sampler;
  void *texture_view;
} KaguraBindGroupEntry;

typedef struct {
  void *next;
  const char *label;
  size_t label_length;
  void *layout;
  size_t entry_count;
  const KaguraBindGroupEntry *entries;
} KaguraBindGroupDescriptor;

void *kagura_bind_group_new(void *layout, int32_t capacity) {
  KaguraBindGroupDescriptor *group =
      calloc(1, sizeof(*group) + (size_t)capacity * sizeof(KaguraBindGroupEntry));
  if (!group) {
    abort();
  }
  group->layout = layout;
  group->entries = (KaguraBindGroupEntry *)(group + 1);
  return group;
}

static KaguraBindGroupEntry *add_entry(void *descriptor, int32_t binding) {
  KaguraBindGroupDescriptor *group = descriptor;
  KaguraBindGroupEntry *entry =
      (KaguraBindGroupEntry *)(group + 1) + group->entry_count;
  group->entry_count += 1;
  entry->binding = (uint32_t)binding;
  return entry;
}

void kagura_bind_group_add_buffer(void *descriptor, int32_t binding,
                                  void *buffer, uint64_t offset,
                                  uint64_t size) {
  KaguraBindGroupEntry *entry = add_entry(descriptor, binding);
  entry->buffer = buffer;
  entry->offset = offset;
  entry->size = size;
}

void kagura_bind_group_add_sampler(void *descriptor, int32_t binding,
                                   void *sampler) {
  add_entry(descriptor, binding)->sampler = sampler;
}

void kagura_bind_group_add_texture(void *descriptor, int32_t binding,
                                   void *view) {
  add_entry(descriptor, binding)->texture_view = view;
}

void kagura_bind_group_free(void *descriptor) { free(descriptor); }
