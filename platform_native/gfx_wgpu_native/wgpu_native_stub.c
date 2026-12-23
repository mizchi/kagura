// WebGPU C API スタブ
// wgpu-native が完全な C API を提供しているため、このファイルは最小限

#include <moonbit.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <stdint.h>
#include <math.h>

// WebGPU と GLFW ヘッダー
#if __has_include("../../../deps/wgpu-native/include/webgpu/webgpu.h")
#include "../../../deps/wgpu-native/include/webgpu/webgpu.h"
#elif __has_include("../../../deps/wgpu-macos/include/webgpu/webgpu.h")
#include "../../../deps/wgpu-macos/include/webgpu/webgpu.h"
#elif __has_include("../../deps/wgpu-native/include/webgpu/webgpu.h")
#include "../../deps/wgpu-native/include/webgpu/webgpu.h"
#elif __has_include("../../deps/wgpu-macos/include/webgpu/webgpu.h")
#include "../../deps/wgpu-macos/include/webgpu/webgpu.h"
#elif __has_include(<webgpu/webgpu.h>)
#include <webgpu/webgpu.h>
#else
#error "webgpu/webgpu.h not found. run: bash scripts/setup-wgpu-native.sh"
#endif

// wgpu-native extension header (provides wgpuDevicePoll etc.)
#if __has_include("../../../deps/wgpu-native/include/webgpu/wgpu.h")
#include "../../../deps/wgpu-native/include/webgpu/wgpu.h"
#elif __has_include("../../../deps/wgpu-macos/include/webgpu/wgpu.h")
#include "../../../deps/wgpu-macos/include/webgpu/wgpu.h"
#elif __has_include("../../deps/wgpu-native/include/webgpu/wgpu.h")
#include "../../deps/wgpu-native/include/webgpu/wgpu.h"
#elif __has_include("../../deps/wgpu-macos/include/webgpu/wgpu.h")
#include "../../deps/wgpu-macos/include/webgpu/wgpu.h"
#elif __has_include(<webgpu/wgpu.h>)
#include <webgpu/wgpu.h>
#endif

// Platform-specific GLFW native expose
#ifdef __APPLE__
  #define GLFW_EXPOSE_NATIVE_COCOA
#elif defined(_WIN32)
  #define GLFW_EXPOSE_NATIVE_WIN32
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

#ifdef _WIN32
#include <windows.h>
#endif

static WGPUTextureFormat g_configured_surface_format = WGPUTextureFormat_BGRA8Unorm;

// readback state
static WGPUBuffer g_readback_buffer = NULL;
static uint32_t g_readback_width = 0;
static uint32_t g_readback_height = 0;
static uint8_t* g_readback_data = NULL;
static int32_t g_readback_valid = 0;
// 直近のフレームは g_readback_buffer にコピー済みで、まだ CPU へ読んでいない。
static int32_t g_readback_pending = 0;
static WGPUDevice g_readback_device = NULL;
static int32_t g_readback_is_rgba = 0;
static int32_t g_readback_resolve_count = 0;

// Forward declarations for readback (defined later in file)
static void moonbit_readback_encode_copy(
    WGPUDevice device, WGPUCommandEncoder encoder, WGPUTexture surface_texture,
    uint32_t tex_width, uint32_t tex_height);
static int32_t moonbit_readback_copy_texture_now(
    WGPUDevice device,
    WGPUQueue queue,
    WGPUTexture texture,
    uint32_t tex_width,
    uint32_t tex_height);

// 1フレーム分の描画計画。頂点・インデックス・バッチを可変長で持つので、
// 三角形数の上限はない (GPU の maxBufferSize だけが上限になる)。
typedef struct {
  float x;
  float y;
  float u;
  float v;
  float r;
  float g;
  float b;
  float a;
} moonbit_payload_vertex;
#define MOONBIT_PAYLOAD_VERTEX_FLOATS 8

// MoonBit 側 (draw_plan.mbt) が同じ並びの Int32 列として渡す。
// 並びを変えるときは両方を直すこと。
typedef struct {
  int32_t kind;         // 0: 頂点なし (組み込み三角形を count 回), 1: indexed geometry
  int32_t first_index;
  int32_t count;        // kind 1: インデックス数, kind 0: 描画回数
  int32_t texture_seed;
  int32_t blend_key;    // moonbit_decode_blend_key を参照
  int32_t dst_image_id;
} moonbit_draw_batch;
#define MOONBIT_DRAW_BATCH_INTS 6
#define MOONBIT_BATCH_BUILTIN 0
#define MOONBIT_BATCH_GEOMETRY 1

// src-alpha / one-minus-src-alpha (alpha は one / one-minus-src-alpha)
#define MOONBIT_BLEND_KEY_ALPHA (2 | (3 << 4) | (0 << 8) | (1 << 12) | (3 << 16) | (0 << 20))

typedef struct {
  moonbit_payload_vertex* vertices;
  uint32_t vertex_count;
  uint32_t vertex_capacity;
  uint32_t* indices;
  uint32_t index_count;
  uint32_t index_capacity;
  moonbit_draw_batch* batches;
  uint32_t batch_count;
  uint32_t batch_capacity;
} moonbit_draw_plan;
static moonbit_draw_plan g_draw_plan;

static WGPUBuffer g_plan_vertex_buffer = NULL;
static uint64_t g_plan_vertex_buffer_size = 0;
static WGPUBuffer g_plan_index_buffer = NULL;
static uint64_t g_plan_index_buffer_size = 0;

#define MOONBIT_MAX_PLANNED_PIPELINE_CACHE_ENTRIES 32
typedef struct {
  int32_t used;
  uintptr_t device_key;
  WGPUTextureFormat format;
  int32_t blend_key;
  WGPUShaderModule shader;
  WGPURenderPipeline pipeline;
  uint64_t stamp;
} moonbit_planned_pipeline_cache_entry;
static moonbit_planned_pipeline_cache_entry g_planned_pipeline_cache[MOONBIT_MAX_PLANNED_PIPELINE_CACHE_ENTRIES];
static uint64_t g_planned_pipeline_cache_stamp = 1;
static int32_t g_planned_pipeline_create_count = 0;

#define MOONBIT_MAX_PLANNED_TEXTURE_CACHE_ENTRIES 256
typedef struct {
  int32_t used;
  uintptr_t device_key;
  int32_t texture_seed;
  uint32_t texture_generation;
  uint32_t texture_width;
  uint32_t texture_height;
  WGPUTexture texture;
  WGPUTextureView texture_view;
  WGPUSampler sampler;
  uint64_t stamp;
} moonbit_planned_texture_cache_entry;
static moonbit_planned_texture_cache_entry g_planned_texture_cache[MOONBIT_MAX_PLANNED_TEXTURE_CACHE_ENTRIES];
static uint64_t g_planned_texture_cache_stamp = 1;

#define MOONBIT_MAX_PLANNED_BIND_GROUP_CACHE_ENTRIES 256
typedef struct {
  int32_t used;
  uintptr_t device_key;
  uintptr_t pipeline_key;
  int32_t texture_seed;
  uint32_t texture_generation;
  WGPUBindGroup bind_group;
  uint64_t stamp;
} moonbit_planned_bind_group_cache_entry;
static moonbit_planned_bind_group_cache_entry g_planned_bind_group_cache[MOONBIT_MAX_PLANNED_BIND_GROUP_CACHE_ENTRIES];
static uint64_t g_planned_bind_group_cache_stamp = 1;

#define MOONBIT_MAX_OFFSCREEN_TARGETS 64
typedef struct {
  int32_t used;
  int32_t image_id;
  uint32_t width;
  uint32_t height;
  WGPUTexture texture;
  WGPUTextureView view;
} moonbit_offscreen_target;
static moonbit_offscreen_target g_offscreen_targets[MOONBIT_MAX_OFFSCREEN_TARGETS];

static moonbit_offscreen_target* moonbit_find_offscreen_target(int32_t image_id) {
  for (int i = 0; i < MOONBIT_MAX_OFFSCREEN_TARGETS; i++) {
    if (g_offscreen_targets[i].used && g_offscreen_targets[i].image_id == image_id) {
      return &g_offscreen_targets[i];
    }
  }
  return NULL;
}

#define MOONBIT_MAX_PLANNED_IMAGE_PALETTE_ENTRIES 512
typedef struct {
  int32_t used;
  int32_t image_id;
  uint32_t generation;
  uint8_t pixels[16];
  uint64_t stamp;
} moonbit_planned_image_palette_entry;
static moonbit_planned_image_palette_entry g_planned_image_palette[MOONBIT_MAX_PLANNED_IMAGE_PALETTE_ENTRIES];
static uint64_t g_planned_image_palette_stamp = 1;

#define MOONBIT_MAX_PLANNED_SOURCE_IMAGE_ENTRIES 256
typedef struct {
  int32_t used;
  int32_t image_id;
  uint32_t width;
  uint32_t height;
  uint32_t generation;
  int32_t upload_mode; // 0: none, 1: full, 2: patch
  int32_t touched_any;
  uint32_t touched_min_x;
  uint32_t touched_min_y;
  uint32_t touched_max_x;
  uint32_t touched_max_y;
  int32_t dirty_has_rect;
  uint32_t dirty_x;
  uint32_t dirty_y;
  uint32_t dirty_width;
  uint32_t dirty_height;
  uint8_t* pixels;
  size_t pixel_length;
  uint64_t stamp;
} moonbit_planned_source_image_entry;
static moonbit_planned_source_image_entry g_planned_source_images[MOONBIT_MAX_PLANNED_SOURCE_IMAGE_ENTRIES];
static uint64_t g_planned_source_image_stamp = 1;

void moonbit_clear_planned_bind_group_cache(void);

// GLFW C implementations are now in mizchi/glfw-mbt package.
// Only the WebGPU Surface bridge remains here.

// ===============================
// WebGPU Surface 作成 (platform-specific)
// ===============================

#ifdef __APPLE__
// macOS: implemented in wgpu_native_stub_macos.m
extern void* moonbit_create_surface_from_glfw(void* instance, GLFWwindow* window);

#elif defined(__linux__)
// Linux: X11 backend
void* moonbit_create_surface_from_glfw(void* instance, GLFWwindow* window) {
  printf("[C] moonbit_create_surface_from_glfw() called (X11)\n");
  printf("[C]   instance=%p, window=%p\n", instance, (void*)window);

  Display* x11_display = glfwGetX11Display();
  Window x11_window = glfwGetX11Window(window);

  WGPUSurfaceSourceXlibWindow x11SurfaceSource = {
    .chain = {
      .next = NULL,
      .sType = WGPUSType_SurfaceSourceXlibWindow
    },
    .display = x11_display,
    .window = (uint64_t)x11_window
  };

  WGPUSurfaceDescriptor surfaceDescriptor = {
    .nextInChain = (WGPUChainedStruct*)&x11SurfaceSource,
    .label = "GLFW Surface (X11)"
  };

  WGPUSurface surface = wgpuInstanceCreateSurface((WGPUInstance)instance, &surfaceDescriptor);
  printf("[C] wgpuInstanceCreateSurface() returned: %p\n", (void*)surface);

  return surface;
}

#elif defined(_WIN32)
// Windows: Win32 backend
void* moonbit_create_surface_from_glfw(void* instance, GLFWwindow* window) {
  printf("[C] moonbit_create_surface_from_glfw() called (Win32)\n");
  printf("[C]   instance=%p, window=%p\n", instance, (void*)window);

  HWND hwnd = glfwGetWin32Window(window);
  HINSTANCE hinstance = GetModuleHandle(NULL);

  WGPUSurfaceSourceWindowsHWND win32SurfaceSource = {
    .chain = {
      .next = NULL,
      .sType = WGPUSType_SurfaceSourceWindowsHWND
    },
    .hinstance = hinstance,
    .hwnd = hwnd
  };

  WGPUSurfaceDescriptor surfaceDescriptor = {
    .nextInChain = (WGPUChainedStruct*)&win32SurfaceSource,
    .label = "GLFW Surface (Win32)"
  };

  WGPUSurface surface = wgpuInstanceCreateSurface((WGPUInstance)instance, &surfaceDescriptor);
  printf("[C] wgpuInstanceCreateSurface() returned: %p\n", (void*)surface);

  return surface;
}

#else
#error "Unsupported platform for surface creation"
#endif

// ===============================
// Adapter 取得（非同期コールバック対応）
// ===============================

// グローバル変数でコールバック結果を保存
static WGPUAdapter g_adapter = NULL;
static WGPURequestAdapterStatus g_adapter_status;
static int g_adapter_received = 0;

// Adapter 取得のコールバック
void adapter_request_callback(
    WGPURequestAdapterStatus status,
    WGPUAdapter adapter,
    WGPUStringView message,
    void* userdata1,
    void* userdata2
) {
  printf("[C] Adapter callback: status=%d, adapter=%p\n", status, (void*)adapter);
  if (message.data && message.length > 0) {
    printf("[C] Message: %.*s\n", (int)message.length, message.data);
  }

  g_adapter_status = status;
  g_adapter = adapter;
  g_adapter_received = 1;
}

// Adapter をリクエストして同期的に待機（MoonBit から呼び出し）
WGPUAdapter moonbit_request_adapter_sync(WGPUInstance instance, WGPUSurface surface) {
  printf("[C] moonbit_request_adapter_sync() called\n");
  printf("[C]   instance=%p, surface=%p\n", (void*)instance, (void*)surface);

  // グローバル変数をリセット
  g_adapter = NULL;
  g_adapter_status = 0;
  g_adapter_received = 0;

  // RequestAdapterOptions を設定
  WGPURequestAdapterOptions options = {
    .nextInChain = NULL,
    .compatibleSurface = surface,
    .powerPreference = WGPUPowerPreference_HighPerformance,
    .backendType = WGPUBackendType_Undefined,  // Metal を自動選択
    .forceFallbackAdapter = 0
  };

  // コールバック情報を設定
  // AllowSpontaneous: コールバックが即座に呼ばれる（wgpuInstanceWaitAny 不要）
  WGPURequestAdapterCallbackInfo callbackInfo = {
    .nextInChain = NULL,
    .mode = WGPUCallbackMode_AllowSpontaneous,
    .callback = adapter_request_callback,
    .userdata1 = NULL,
    .userdata2 = NULL
  };

  // Adapter をリクエスト（非同期）
  printf("[C] Calling wgpuInstanceRequestAdapter...\n");
  WGPUFuture future = wgpuInstanceRequestAdapter(instance, &options, callbackInfo);
  printf("[C] Got future: id=%llu\n", future.id);

  // AllowSpontaneous モードではコールバックが即座に呼ばれる
  // 念のため少し待機
  for (int i = 0; i < 100 && !g_adapter_received; i++) {
    // スピンウェイト
  }

  if (!g_adapter_received) {
    printf("[ERROR] Callback not called: received=%d\n", g_adapter_received);
    return NULL;
  }

  if (g_adapter_status != WGPURequestAdapterStatus_Success) {
    printf("[ERROR] Adapter request failed: status=%d\n", g_adapter_status);
    return NULL;
  }

  printf("[C] ✓ Adapter acquired successfully: %p\n", (void*)g_adapter);
  WGPUAdapterInfo info = {0};
  if (wgpuAdapterGetInfo(g_adapter, &info) == WGPUStatus_Success) {
    printf("[C] adapter: %.*s backend=%d\n",
           (int)info.device.length, info.device.data ? info.device.data : "",
           (int)info.backendType);
    wgpuAdapterInfoFreeMembers(info);
  }
  return g_adapter;
}

// ===============================
// Device 取得（非同期コールバック対応）
// ===============================

// グローバル変数でコールバック結果を保存
static WGPUDevice g_device = NULL;
static WGPURequestDeviceStatus g_device_status;
static int g_device_received = 0;

// Device 取得のコールバック
void device_request_callback(
    WGPURequestDeviceStatus status,
    WGPUDevice device,
    WGPUStringView message,
    void* userdata1,
    void* userdata2
) {
  printf("[C] Device callback: status=%d, device=%p\n", status, (void*)device);
  if (message.data && message.length > 0) {
    printf("[C] Message: %.*s\n", (int)message.length, message.data);
  }

  g_device_status = status;
  g_device = device;
  g_device_received = 1;
}

// Device をリクエストして同期的に待機（MoonBit から呼び出し）
WGPUDevice moonbit_request_device_sync(WGPUAdapter adapter) {
  printf("[C] moonbit_request_device_sync() called\n");
  printf("[C]   adapter=%p\n", (void*)adapter);

  // グローバル変数をリセット
  g_device = NULL;
  g_device_status = 0;
  g_device_received = 0;

  // DeviceDescriptor を設定（最小限）
  WGPUDeviceDescriptor descriptor = {
    .nextInChain = NULL,
    .label = "Main Device",
    .requiredFeatureCount = 0,
    .requiredFeatures = NULL,
    .requiredLimits = NULL,
    .defaultQueue = {
      .nextInChain = NULL,
      .label = "Main Queue"
    },
    .deviceLostCallbackInfo = {
      .nextInChain = NULL,
      .mode = WGPUCallbackMode_AllowSpontaneous,
      .callback = NULL
    },
    .uncapturedErrorCallbackInfo = {
      .nextInChain = NULL,
      .callback = NULL
    }
  };

  // コールバック情報を設定
  WGPURequestDeviceCallbackInfo callbackInfo = {
    .nextInChain = NULL,
    .mode = WGPUCallbackMode_AllowSpontaneous,
    .callback = device_request_callback,
    .userdata1 = NULL,
    .userdata2 = NULL
  };

  // Device をリクエスト（非同期）
  printf("[C] Calling wgpuAdapterRequestDevice...\n");
  WGPUFuture future = wgpuAdapterRequestDevice(adapter, &descriptor, callbackInfo);
  printf("[C] Got future: id=%llu\n", future.id);

  // AllowSpontaneous モードではコールバックが即座に呼ばれる
  for (int i = 0; i < 100 && !g_device_received; i++) {
    // スピンウェイト
  }

  if (!g_device_received) {
    printf("[ERROR] Device callback not called: received=%d\n", g_device_received);
    return NULL;
  }

  if (g_device_status != WGPURequestDeviceStatus_Success) {
    printf("[ERROR] Device request failed: status=%d\n", g_device_status);
    return NULL;
  }

  printf("[C] ✓ Device acquired successfully: %p\n", (void*)g_device);
  return g_device;
}

// Queue を取得（Device から）
WGPUQueue moonbit_device_get_queue(WGPUDevice device) {
  printf("[C] moonbit_device_get_queue() called\n");
  printf("[C]   device=%p\n", (void*)device);

  WGPUQueue queue = wgpuDeviceGetQueue(device);
  printf("[C] ✓ Queue acquired: %p\n", (void*)queue);

  return queue;
}

// ===============================
// Surface Configuration
// ===============================

// Surface を設定（MoonBit から呼び出し）
void moonbit_configure_surface(
    WGPUSurface surface,
    WGPUDevice device,
    WGPUAdapter adapter,
    uint32_t width,
    uint32_t height
) {
  printf("[C] moonbit_configure_surface() called\n");
  printf("[C]   surface=%p, device=%p, adapter=%p, size=%dx%d\n",
         (void*)surface, (void*)device, (void*)adapter, width, height);

  // Surface の capabilities を取得
  WGPUSurfaceCapabilities capabilities = {0};
  WGPUStatus status = wgpuSurfaceGetCapabilities(surface, adapter, &capabilities);

  if (status != WGPUStatus_Success) {
    printf("[ERROR] Failed to get surface capabilities: status=%d\n", status);
    return;
  }

  printf("[C] Surface capabilities:\n");
  printf("[C]   formatCount=%zu\n", capabilities.formatCount);
  if (capabilities.formatCount > 0) {
    printf("[C]   format[0]=%d\n", capabilities.formats[0]);
  }

  // 色は sRGB のまま計算・合成する (Web の canvas と CPU ラスタライザと同じ)。
  // 書き込み時に変換が入る *Srgb は、他に選べないときだけ使う。その場合は
  // ブレンドがリニア空間になり、半透明だけ CPU ラスタライザより明るくなる。
  WGPUTextureFormat format = capabilities.formatCount > 0
    ? capabilities.formats[0]
    : WGPUTextureFormat_BGRA8Unorm;
  for (size_t i = 0; i < capabilities.formatCount; i++) {
    if (capabilities.formats[i] == WGPUTextureFormat_BGRA8Unorm ||
        capabilities.formats[i] == WGPUTextureFormat_RGBA8Unorm) {
      format = capabilities.formats[i];
      break;
    }
  }
  g_configured_surface_format = format;

  printf("[C] Using format: %d\n", format);

  // Surface を設定
  WGPUSurfaceConfiguration config = {
    .nextInChain = NULL,
    .device = device,
    .format = format,
    .usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_CopySrc,
    .width = width,
    .height = height,
    .viewFormatCount = 0,
    .viewFormats = NULL,
    .alphaMode = WGPUCompositeAlphaMode_Auto,
    .presentMode = WGPUPresentMode_Fifo
  };

  wgpuSurfaceConfigure(surface, &config);
  printf("[C] ✓ Surface configured successfully\n");

  // capabilities のメモリを解放
  wgpuSurfaceCapabilitiesFreeMembers(capabilities);
}

int32_t moonbit_configured_surface_format(void) {
  return (int32_t)g_configured_surface_format;
}

// ===============================
// Shader Module
// ===============================

// UTF-16 文字列を UTF-8 に変換（ASCII範囲のみ）
char* utf16_to_utf8(uint16_t* utf16_str) {
  if (!utf16_str) return NULL;

  // 文字列長を計算
  size_t len = 0;
  while (utf16_str[len] != 0) {
    len++;
  }

  // UTF-8 バッファを確保（ASCII範囲なので長さは同じ）
  char* utf8_str = (char*)malloc(len + 1);
  if (!utf8_str) return NULL;

  // 変換（ASCII範囲のみ）
  for (size_t i = 0; i < len; i++) {
    utf8_str[i] = (utf16_str[i] < 0x80) ? utf16_str[i] : '?';
  }
  utf8_str[len] = '\0';

  return utf8_str;
}

static WGPUShaderModule moonbit_create_shader_module_from_utf8(
    WGPUDevice device,
    const char* wgsl_code
) {
  if (device == NULL || wgsl_code == NULL) {
    return NULL;
  }

  WGPUShaderSourceWGSL wgslDesc = {
    .chain = {
      .next = NULL,
      .sType = WGPUSType_ShaderSourceWGSL
    },
    .code = {
      .data = wgsl_code,
      .length = strlen(wgsl_code)
    }
  };

  WGPUShaderModuleDescriptor descriptor = {
    .nextInChain = (WGPUChainedStruct*)&wgslDesc,
    .label = "Dynamic Payload Shader"
  };

  return wgpuDeviceCreateShaderModule(device, &descriptor);
}

// ShaderModule を作成（WGSL シェーダーコードから）
void* moonbit_create_shader_module(WGPUDevice device, uint16_t* wgsl_code_utf16) {
  printf("[C] moonbit_create_shader_module() called\n");
  printf("[C]   device=%p\n", (void*)device);

  // UTF-16 → UTF-8 変換
  char* wgsl_code = utf16_to_utf8(wgsl_code_utf16);
  if (!wgsl_code) {
    printf("[ERROR] Failed to convert WGSL code\n");
    return NULL;
  }

  printf("[C] WGSL code (first 100 chars):\n%.*s\n", 100, wgsl_code);

  // ShaderSourceWGSL を作成
  WGPUShaderSourceWGSL wgslDesc = {
    .chain = {
      .next = NULL,
      .sType = WGPUSType_ShaderSourceWGSL
    },
    .code = {
      .data = wgsl_code,
      .length = strlen(wgsl_code)
    }
  };

  // ShaderModuleDescriptor を作成
  WGPUShaderModuleDescriptor descriptor = {
    .nextInChain = (WGPUChainedStruct*)&wgslDesc,
    .label = "Triangle Shader"
  };

  // ShaderModule を作成
  WGPUShaderModule shaderModule = wgpuDeviceCreateShaderModule(device, &descriptor);
  printf("[C] ✓ ShaderModule created: %p\n", (void*)shaderModule);

  free(wgsl_code);
  return shaderModule;
}

// ===============================
// Render Pipeline
// ===============================

// シンプルな RenderPipeline を作成（三角形描画用）
void* moonbit_create_render_pipeline(
    WGPUDevice device,
    WGPUShaderModule shaderModule,
    uint32_t format
) {
  printf("[C] moonbit_create_render_pipeline() called\n");
  printf("[C]   device=%p, shader=%p, format=%d\n",
         (void*)device, (void*)shaderModule, format);

  // Vertex state（頂点なし、シェーダーで生成）
  WGPUVertexState vertexState = {
    .module = shaderModule,
    .entryPoint = {.data = "vs_main", .length = 7},
    .constantCount = 0,
    .constants = NULL,
    .bufferCount = 0,
    .buffers = NULL
  };

  // Fragment state with alpha blending
  static WGPUBlendState alphaBlend = {
    .color = {
      .operation = WGPUBlendOperation_Add,
      .srcFactor = WGPUBlendFactor_One,
      .dstFactor = WGPUBlendFactor_OneMinusSrcAlpha,
    },
    .alpha = {
      .operation = WGPUBlendOperation_Add,
      .srcFactor = WGPUBlendFactor_One,
      .dstFactor = WGPUBlendFactor_OneMinusSrcAlpha,
    },
  };
  WGPUColorTargetState colorTarget = {
    .format = format,
    .blend = &alphaBlend,
    .writeMask = WGPUColorWriteMask_All
  };

  WGPUFragmentState fragmentState = {
    .module = shaderModule,
    .entryPoint = {.data = "fs_main", .length = 7},
    .constantCount = 0,
    .constants = NULL,
    .targetCount = 1,
    .targets = &colorTarget
  };

  // RenderPipelineDescriptor
  WGPURenderPipelineDescriptor descriptor = {
    .nextInChain = NULL,
    .label = "Triangle Pipeline",
    .layout = NULL,  // Auto layout
    .vertex = vertexState,
    .primitive = {
      .topology = WGPUPrimitiveTopology_TriangleList,
      .stripIndexFormat = WGPUIndexFormat_Undefined,
      .frontFace = WGPUFrontFace_CCW,
      .cullMode = WGPUCullMode_None
    },
    .depthStencil = NULL,
    .multisample = {
      .count = 1,
      .mask = 0xFFFFFFFF,
      .alphaToCoverageEnabled = 0
    },
    .fragment = &fragmentState
  };

  WGPURenderPipeline pipeline = wgpuDeviceCreateRenderPipeline(device, &descriptor);
  printf("[C] ✓ RenderPipeline created: %p\n", (void*)pipeline);

  return pipeline;
}

static uint64_t moonbit_next_planned_pipeline_cache_stamp(void) {
  uint64_t stamp = g_planned_pipeline_cache_stamp;
  g_planned_pipeline_cache_stamp += 1;
  if (g_planned_pipeline_cache_stamp == 0) {
    g_planned_pipeline_cache_stamp = 1;
  }
  return stamp;
}

static void moonbit_release_planned_pipeline_cache_entry(
    moonbit_planned_pipeline_cache_entry* entry
) {
  if (entry == NULL || entry->used == 0) {
    return;
  }
  if (entry->pipeline != NULL) {
    wgpuRenderPipelineRelease(entry->pipeline);
  }
  if (entry->shader != NULL) {
    wgpuShaderModuleRelease(entry->shader);
  }
  entry->used = 0;
  entry->device_key = 0;
  entry->format = WGPUTextureFormat_Undefined;
  entry->blend_key = 0;
  entry->shader = NULL;
  entry->pipeline = NULL;
  entry->stamp = 0;
}

void moonbit_clear_planned_pipeline_cache(void) {
  moonbit_clear_planned_bind_group_cache();
  for (int i = 0; i < MOONBIT_MAX_PLANNED_PIPELINE_CACHE_ENTRIES; i++) {
    moonbit_release_planned_pipeline_cache_entry(&g_planned_pipeline_cache[i]);
  }
  g_planned_pipeline_cache_stamp = 1;

  if (g_plan_vertex_buffer != NULL) {
    wgpuBufferRelease(g_plan_vertex_buffer);
    g_plan_vertex_buffer = NULL;
  }
  g_plan_vertex_buffer_size = 0;
  if (g_plan_index_buffer != NULL) {
    wgpuBufferRelease(g_plan_index_buffer);
    g_plan_index_buffer = NULL;
  }
  g_plan_index_buffer_size = 0;
}

// これまでに作った 2D パイプライン数。色ごとに増えないことをテストで見る。
int32_t moonbit_planned_pipeline_create_count(void) {
  return g_planned_pipeline_create_count;
}

static uint64_t moonbit_next_planned_texture_cache_stamp(void) {
  uint64_t stamp = g_planned_texture_cache_stamp;
  g_planned_texture_cache_stamp += 1;
  if (g_planned_texture_cache_stamp == 0) {
    g_planned_texture_cache_stamp = 1;
  }
  return stamp;
}

static void moonbit_release_planned_texture_cache_entry(
    moonbit_planned_texture_cache_entry* entry
) {
  if (entry == NULL || entry->used == 0) {
    return;
  }
  if (entry->sampler != NULL) {
    wgpuSamplerRelease(entry->sampler);
  }
  if (entry->texture_view != NULL) {
    wgpuTextureViewRelease(entry->texture_view);
  }
  if (entry->texture != NULL) {
    wgpuTextureRelease(entry->texture);
  }
  entry->used = 0;
  entry->device_key = 0;
  entry->texture_seed = 0;
  entry->texture_generation = 0;
  entry->texture_width = 0;
  entry->texture_height = 0;
  entry->texture = NULL;
  entry->texture_view = NULL;
  entry->sampler = NULL;
  entry->stamp = 0;
}

void moonbit_clear_planned_texture_cache(void) {
  moonbit_clear_planned_bind_group_cache();
  for (int i = 0; i < MOONBIT_MAX_PLANNED_TEXTURE_CACHE_ENTRIES; i++) {
    moonbit_release_planned_texture_cache_entry(&g_planned_texture_cache[i]);
  }
  g_planned_texture_cache_stamp = 1;
}

static uint64_t moonbit_next_planned_bind_group_cache_stamp(void) {
  uint64_t stamp = g_planned_bind_group_cache_stamp;
  g_planned_bind_group_cache_stamp += 1;
  if (g_planned_bind_group_cache_stamp == 0) {
    g_planned_bind_group_cache_stamp = 1;
  }
  return stamp;
}

static void moonbit_release_planned_bind_group_cache_entry(
    moonbit_planned_bind_group_cache_entry* entry
) {
  if (entry == NULL || entry->used == 0) {
    return;
  }
  if (entry->bind_group != NULL) {
    wgpuBindGroupRelease(entry->bind_group);
  }
  entry->used = 0;
  entry->device_key = 0;
  entry->pipeline_key = 0;
  entry->texture_seed = 0;
  entry->texture_generation = 0;
  entry->bind_group = NULL;
  entry->stamp = 0;
}

void moonbit_clear_planned_bind_group_cache(void) {
  for (int i = 0; i < MOONBIT_MAX_PLANNED_BIND_GROUP_CACHE_ENTRIES; i++) {
    moonbit_release_planned_bind_group_cache_entry(&g_planned_bind_group_cache[i]);
  }
  g_planned_bind_group_cache_stamp = 1;
}

static uint8_t moonbit_clamp_u8_channel(int32_t value) {
  if (value < 0) {
    return 0;
  }
  if (value > 255) {
    return 255;
  }
  return (uint8_t)value;
}

static uint32_t moonbit_next_resource_generation(uint32_t current) {
  if (current == UINT32_MAX) {
    return 1U;
  }
  if (current == 0U) {
    return 1U;
  }
  return current + 1U;
}

static uint64_t moonbit_next_planned_image_palette_stamp(void) {
  uint64_t stamp = g_planned_image_palette_stamp;
  g_planned_image_palette_stamp += 1;
  if (g_planned_image_palette_stamp == 0) {
    g_planned_image_palette_stamp = 1;
  }
  return stamp;
}

static moonbit_planned_image_palette_entry* moonbit_lookup_planned_image_palette_entry(
    int32_t image_id,
    int touch_stamp
) {
  if (image_id < 0) {
    return NULL;
  }
  for (int i = 0; i < MOONBIT_MAX_PLANNED_IMAGE_PALETTE_ENTRIES; i++) {
    moonbit_planned_image_palette_entry* entry = &g_planned_image_palette[i];
    if (entry->used != 0 && entry->image_id == image_id) {
      if (touch_stamp != 0) {
        entry->stamp = moonbit_next_planned_image_palette_stamp();
      }
      return entry;
    }
  }
  return NULL;
}

void moonbit_clear_planned_image_palette_registry(void) {
  for (int i = 0; i < MOONBIT_MAX_PLANNED_IMAGE_PALETTE_ENTRIES; i++) {
    g_planned_image_palette[i].used = 0;
    g_planned_image_palette[i].image_id = 0;
    g_planned_image_palette[i].generation = 0;
    memset(g_planned_image_palette[i].pixels, 0, sizeof(g_planned_image_palette[i].pixels));
    g_planned_image_palette[i].stamp = 0;
  }
  g_planned_image_palette_stamp = 1;
  moonbit_clear_planned_texture_cache();
}

void moonbit_register_planned_image_palette(
    int32_t image_id,
    int32_t p00_r,
    int32_t p00_g,
    int32_t p00_b,
    int32_t p00_a,
    int32_t p10_r,
    int32_t p10_g,
    int32_t p10_b,
    int32_t p10_a,
    int32_t p01_r,
    int32_t p01_g,
    int32_t p01_b,
    int32_t p01_a,
    int32_t p11_r,
    int32_t p11_g,
    int32_t p11_b,
    int32_t p11_a
) {
  if (image_id < 0) {
    return;
  }

  moonbit_planned_image_palette_entry* entry = moonbit_lookup_planned_image_palette_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    int empty_index = -1;
    int lru_index = 0;
    uint64_t lru_stamp = UINT64_MAX;
    for (int i = 0; i < MOONBIT_MAX_PLANNED_IMAGE_PALETTE_ENTRIES; i++) {
      moonbit_planned_image_palette_entry* cursor = &g_planned_image_palette[i];
      if (cursor->used == 0) {
        if (empty_index < 0) {
          empty_index = i;
        }
        continue;
      }
      if (cursor->stamp < lru_stamp) {
        lru_stamp = cursor->stamp;
        lru_index = i;
      }
    }
    const int chosen_index = empty_index >= 0 ? empty_index : lru_index;
    entry = &g_planned_image_palette[chosen_index];
    if (entry->used != 0 && entry->image_id != image_id) {
      entry->generation = 0;
    }
  }

  entry->used = 1;
  entry->image_id = image_id;
  entry->pixels[0] = moonbit_clamp_u8_channel(p00_r);
  entry->pixels[1] = moonbit_clamp_u8_channel(p00_g);
  entry->pixels[2] = moonbit_clamp_u8_channel(p00_b);
  entry->pixels[3] = moonbit_clamp_u8_channel(p00_a);
  entry->pixels[4] = moonbit_clamp_u8_channel(p10_r);
  entry->pixels[5] = moonbit_clamp_u8_channel(p10_g);
  entry->pixels[6] = moonbit_clamp_u8_channel(p10_b);
  entry->pixels[7] = moonbit_clamp_u8_channel(p10_a);
  entry->pixels[8] = moonbit_clamp_u8_channel(p01_r);
  entry->pixels[9] = moonbit_clamp_u8_channel(p01_g);
  entry->pixels[10] = moonbit_clamp_u8_channel(p01_b);
  entry->pixels[11] = moonbit_clamp_u8_channel(p01_a);
  entry->pixels[12] = moonbit_clamp_u8_channel(p11_r);
  entry->pixels[13] = moonbit_clamp_u8_channel(p11_g);
  entry->pixels[14] = moonbit_clamp_u8_channel(p11_b);
  entry->pixels[15] = moonbit_clamp_u8_channel(p11_a);
  entry->generation = moonbit_next_resource_generation(entry->generation);
  entry->stamp = moonbit_next_planned_image_palette_stamp();
}

int32_t moonbit_planned_image_palette_registry_count(void) {
  int32_t count = 0;
  for (int i = 0; i < MOONBIT_MAX_PLANNED_IMAGE_PALETTE_ENTRIES; i++) {
    if (g_planned_image_palette[i].used != 0) {
      count += 1;
    }
  }
  return count;
}

int32_t moonbit_planned_image_palette_channel(
    int32_t image_id,
    int32_t pixel_index,
    int32_t channel_index
) {
  if (pixel_index < 0 || pixel_index >= 4) {
    return -1;
  }
  if (channel_index < 0 || channel_index >= 4) {
    return -1;
  }
  moonbit_planned_image_palette_entry* entry = moonbit_lookup_planned_image_palette_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    return -1;
  }
  const int offset = pixel_index * 4 + channel_index;
  return (int32_t)entry->pixels[offset];
}

int32_t moonbit_planned_image_palette_generation(int32_t image_id) {
  moonbit_planned_image_palette_entry* entry = moonbit_lookup_planned_image_palette_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    return -1;
  }
  return (int32_t)entry->generation;
}

static uint64_t moonbit_next_planned_source_image_stamp(void) {
  uint64_t stamp = g_planned_source_image_stamp;
  g_planned_source_image_stamp += 1;
  if (g_planned_source_image_stamp == 0) {
    g_planned_source_image_stamp = 1;
  }
  return stamp;
}

static void moonbit_release_planned_source_image_entry(
    moonbit_planned_source_image_entry* entry
) {
  if (entry == NULL || entry->used == 0) {
    return;
  }
  if (entry->pixels != NULL) {
    free(entry->pixels);
  }
  entry->used = 0;
  entry->image_id = 0;
  entry->width = 0;
  entry->height = 0;
  entry->generation = 0;
  entry->upload_mode = 0;
  entry->touched_any = 0;
  entry->touched_min_x = 0;
  entry->touched_min_y = 0;
  entry->touched_max_x = 0;
  entry->touched_max_y = 0;
  entry->dirty_has_rect = 0;
  entry->dirty_x = 0;
  entry->dirty_y = 0;
  entry->dirty_width = 0;
  entry->dirty_height = 0;
  entry->pixels = NULL;
  entry->pixel_length = 0;
  entry->stamp = 0;
}

static moonbit_planned_source_image_entry* moonbit_lookup_planned_source_image_entry(
    int32_t image_id,
    int touch_stamp
) {
  if (image_id < 0) {
    return NULL;
  }
  for (int i = 0; i < MOONBIT_MAX_PLANNED_SOURCE_IMAGE_ENTRIES; i++) {
    moonbit_planned_source_image_entry* entry = &g_planned_source_images[i];
    if (entry->used != 0 && entry->image_id == image_id) {
      if (touch_stamp != 0) {
        entry->stamp = moonbit_next_planned_source_image_stamp();
      }
      return entry;
    }
  }
  return NULL;
}

static void moonbit_reset_source_image_upload_state(
    moonbit_planned_source_image_entry* entry,
    int32_t upload_mode
) {
  if (entry == NULL) {
    return;
  }
  entry->upload_mode = upload_mode;
  entry->touched_any = 0;
  entry->touched_min_x = 0;
  entry->touched_min_y = 0;
  entry->touched_max_x = 0;
  entry->touched_max_y = 0;
}

static void moonbit_mark_source_image_touched(
    moonbit_planned_source_image_entry* entry,
    uint32_t x,
    uint32_t y
) {
  if (entry == NULL) {
    return;
  }
  if (entry->touched_any == 0) {
    entry->touched_any = 1;
    entry->touched_min_x = x;
    entry->touched_max_x = x;
    entry->touched_min_y = y;
    entry->touched_max_y = y;
    return;
  }
  if (x < entry->touched_min_x) {
    entry->touched_min_x = x;
  }
  if (x > entry->touched_max_x) {
    entry->touched_max_x = x;
  }
  if (y < entry->touched_min_y) {
    entry->touched_min_y = y;
  }
  if (y > entry->touched_max_y) {
    entry->touched_max_y = y;
  }
}

// 転送前に同じ画像へ複数回パッチが当たると、最後の矩形だけでは先の変更を取りこぼす。
// GPU へ転送するまでは全パッチを囲む矩形を持つ。
static void moonbit_merge_source_image_dirty_rect(
    moonbit_planned_source_image_entry* entry
) {
  uint32_t min_x = entry->touched_min_x;
  uint32_t min_y = entry->touched_min_y;
  uint32_t max_x = entry->touched_max_x;
  uint32_t max_y = entry->touched_max_y;
  if (entry->dirty_has_rect != 0) {
    const uint32_t dirty_max_x = entry->dirty_x + entry->dirty_width - 1U;
    const uint32_t dirty_max_y = entry->dirty_y + entry->dirty_height - 1U;
    if (entry->dirty_x < min_x) min_x = entry->dirty_x;
    if (entry->dirty_y < min_y) min_y = entry->dirty_y;
    if (dirty_max_x > max_x) max_x = dirty_max_x;
    if (dirty_max_y > max_y) max_y = dirty_max_y;
  }
  entry->dirty_has_rect = 1;
  entry->dirty_x = min_x;
  entry->dirty_y = min_y;
  entry->dirty_width = max_x - min_x + 1U;
  entry->dirty_height = max_y - min_y + 1U;
}

void moonbit_clear_planned_source_image_registry(void) {
  for (int i = 0; i < MOONBIT_MAX_PLANNED_SOURCE_IMAGE_ENTRIES; i++) {
    moonbit_release_planned_source_image_entry(&g_planned_source_images[i]);
  }
  g_planned_source_image_stamp = 1;
  moonbit_clear_planned_texture_cache();
}

void moonbit_begin_planned_source_image_upload(
    int32_t image_id,
    int32_t width,
    int32_t height
) {
  if (image_id < 0) {
    return;
  }
  const uint32_t safe_width = width <= 0 ? 1U : (uint32_t)width;
  const uint32_t safe_height = height <= 0 ? 1U : (uint32_t)height;
  const size_t pixel_length = (size_t)safe_width * (size_t)safe_height * 4U;
  if (pixel_length == 0) {
    return;
  }

  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    int empty_index = -1;
    int lru_index = 0;
    uint64_t lru_stamp = UINT64_MAX;
    for (int i = 0; i < MOONBIT_MAX_PLANNED_SOURCE_IMAGE_ENTRIES; i++) {
      moonbit_planned_source_image_entry* cursor = &g_planned_source_images[i];
      if (cursor->used == 0) {
        if (empty_index < 0) {
          empty_index = i;
        }
        continue;
      }
      if (cursor->stamp < lru_stamp) {
        lru_stamp = cursor->stamp;
        lru_index = i;
      }
    }
    const int chosen_index = empty_index >= 0 ? empty_index : lru_index;
    entry = &g_planned_source_images[chosen_index];
    if (entry->used != 0) {
      moonbit_release_planned_source_image_entry(entry);
    }
  } else if (entry->pixels != NULL) {
    free(entry->pixels);
    entry->pixels = NULL;
  }

  uint8_t* pixels = (uint8_t*)malloc(pixel_length);
  if (pixels == NULL) {
    moonbit_release_planned_source_image_entry(entry);
    return;
  }
  memset(pixels, 0, pixel_length);
  entry->used = 1;
  entry->image_id = image_id;
  entry->width = safe_width;
  entry->height = safe_height;
  entry->pixels = pixels;
  entry->pixel_length = pixel_length;
  entry->dirty_has_rect = 0;
  entry->dirty_x = 0;
  entry->dirty_y = 0;
  entry->dirty_width = 0;
  entry->dirty_height = 0;
  moonbit_reset_source_image_upload_state(entry, 1);
  entry->stamp = moonbit_next_planned_source_image_stamp();
}

int32_t moonbit_begin_planned_source_image_patch(int32_t image_id) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL || entry->pixels == NULL || entry->width == 0 || entry->height == 0) {
    return 0;
  }
  moonbit_reset_source_image_upload_state(entry, 2);
  return 1;
}

void moonbit_set_planned_source_image_pixel(
    int32_t image_id,
    int32_t x,
    int32_t y,
    int32_t r,
    int32_t g,
    int32_t b,
    int32_t a
) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL || entry->pixels == NULL) {
    return;
  }
  if (x < 0 || y < 0) {
    return;
  }
  const uint32_t ux = (uint32_t)x;
  const uint32_t uy = (uint32_t)y;
  if (ux >= entry->width || uy >= entry->height) {
    return;
  }
  const size_t offset = ((size_t)uy * (size_t)entry->width + (size_t)ux) * 4U;
  if (offset + 3 >= entry->pixel_length) {
    return;
  }
  entry->pixels[offset + 0] = moonbit_clamp_u8_channel(r);
  entry->pixels[offset + 1] = moonbit_clamp_u8_channel(g);
  entry->pixels[offset + 2] = moonbit_clamp_u8_channel(b);
  entry->pixels[offset + 3] = moonbit_clamp_u8_channel(a);
  moonbit_mark_source_image_touched(entry, ux, uy);
  entry->stamp = moonbit_next_planned_source_image_stamp();
}

// 矩形をまとめて書く。rgba は width * height * 4 バイトで行間の詰め物なし。
// begin / end の間で呼ぶ。範囲外なら何もせず 0 を返す。
int32_t moonbit_set_planned_source_image_region(
    int32_t image_id,
    int32_t x,
    int32_t y,
    int32_t width,
    int32_t height,
    const uint8_t* rgba
) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL || entry->pixels == NULL || rgba == NULL ||
      x < 0 || y < 0 || width <= 0 || height <= 0 ||
      (int64_t)x + width > (int64_t)entry->width ||
      (int64_t)y + height > (int64_t)entry->height) {
    return 0;
  }
  const size_t row_bytes = (size_t)width * 4U;
  for (int32_t row = 0; row < height; row++) {
    const size_t offset =
      ((size_t)(y + row) * (size_t)entry->width + (size_t)x) * 4U;
    memcpy(entry->pixels + offset, rgba + (size_t)row * row_bytes, row_bytes);
  }
  moonbit_mark_source_image_touched(entry, (uint32_t)x, (uint32_t)y);
  moonbit_mark_source_image_touched(
    entry, (uint32_t)(x + width - 1), (uint32_t)(y + height - 1));
  entry->stamp = moonbit_next_planned_source_image_stamp();
  return 1;
}

void moonbit_end_planned_source_image_upload(int32_t image_id) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    return;
  }
  if (entry->upload_mode == 1) {
    entry->dirty_has_rect = 1;
    entry->dirty_x = 0;
    entry->dirty_y = 0;
    entry->dirty_width = entry->width;
    entry->dirty_height = entry->height;
  } else if (entry->upload_mode == 2 && entry->touched_any != 0) {
    moonbit_merge_source_image_dirty_rect(entry);
  }
  entry->generation = moonbit_next_resource_generation(entry->generation);
  moonbit_reset_source_image_upload_state(entry, 0);
  entry->stamp = moonbit_next_planned_source_image_stamp();
}

int32_t moonbit_end_planned_source_image_patch(int32_t image_id) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL || entry->upload_mode != 2) {
    return 0;
  }
  if (entry->touched_any == 0) {
    moonbit_reset_source_image_upload_state(entry, 0);
    return 0;
  }
  moonbit_merge_source_image_dirty_rect(entry);
  entry->generation = moonbit_next_resource_generation(entry->generation);
  moonbit_reset_source_image_upload_state(entry, 0);
  entry->stamp = moonbit_next_planned_source_image_stamp();
  return 1;
}

int32_t moonbit_planned_source_image_registry_count(void) {
  int32_t count = 0;
  for (int i = 0; i < MOONBIT_MAX_PLANNED_SOURCE_IMAGE_ENTRIES; i++) {
    if (g_planned_source_images[i].used != 0) {
      count += 1;
    }
  }
  return count;
}

int32_t moonbit_planned_source_image_width(int32_t image_id) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    return -1;
  }
  return (int32_t)entry->width;
}

int32_t moonbit_planned_source_image_height(int32_t image_id) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    return -1;
  }
  return (int32_t)entry->height;
}

int32_t moonbit_planned_source_image_generation(int32_t image_id) {
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL) {
    return -1;
  }
  return (int32_t)entry->generation;
}

int32_t moonbit_planned_source_image_pixel_channel(
    int32_t image_id,
    int32_t x,
    int32_t y,
    int32_t channel_index
) {
  if (channel_index < 0 || channel_index > 3) {
    return -1;
  }
  moonbit_planned_source_image_entry* entry = moonbit_lookup_planned_source_image_entry(
    image_id,
    0
  );
  if (entry == NULL || entry->pixels == NULL || x < 0 || y < 0) {
    return -1;
  }
  const uint32_t ux = (uint32_t)x;
  const uint32_t uy = (uint32_t)y;
  if (ux >= entry->width || uy >= entry->height) {
    return -1;
  }
  const size_t offset =
    ((size_t)uy * (size_t)entry->width + (size_t)ux) * 4U + (size_t)channel_index;
  if (offset >= entry->pixel_length) {
    return -1;
  }
  return (int32_t)entry->pixels[offset];
}

static uint32_t moonbit_fill_seed_texture_pixels(int32_t texture_seed, uint8_t out_pixels[16]) {
  if (out_pixels == NULL) {
    return 0U;
  }
  moonbit_planned_image_palette_entry* entry = moonbit_lookup_planned_image_palette_entry(
    texture_seed,
    1
  );
  if (entry != NULL) {
    memcpy(out_pixels, entry->pixels, sizeof(entry->pixels));
    return entry->generation;
  }
  // 未登録の id は白。Web の既定テクスチャと CPU ラスタライザに合わせ、
  // 色 (頂点色) がそのまま出る。
  memset(out_pixels, 255, 16);
  return 0U;
}

static int moonbit_create_seed_texture_resources(
    WGPUDevice device,
    WGPUQueue queue,
    int32_t texture_seed,
    WGPUTexture* out_texture,
    WGPUTextureView* out_texture_view,
    WGPUSampler* out_sampler,
    uint32_t* out_texture_generation,
    uint32_t* out_texture_width,
    uint32_t* out_texture_height
) {
  if (device == NULL || queue == NULL ||
      out_texture == NULL || out_texture_view == NULL || out_sampler == NULL ||
      out_texture_generation == NULL || out_texture_width == NULL ||
      out_texture_height == NULL) {
    return 0;
  }
  *out_texture = NULL;
  *out_texture_view = NULL;
  *out_sampler = NULL;
  *out_texture_generation = 0U;
  *out_texture_width = 0U;
  *out_texture_height = 0U;

  uint8_t fallback_pixels[16];
  const uint8_t* pixel_data = fallback_pixels;
  size_t pixel_data_size = sizeof(fallback_pixels);
  uint32_t texture_width = 2;
  uint32_t texture_height = 2;
  uint32_t resolved_generation = 0U;
  moonbit_planned_source_image_entry* source_image =
    moonbit_lookup_planned_source_image_entry(texture_seed, 1);
  if (source_image != NULL &&
      source_image->pixels != NULL &&
      source_image->width > 0 &&
      source_image->height > 0 &&
      source_image->pixel_length >= (size_t)source_image->width * (size_t)source_image->height * 4U) {
    pixel_data = source_image->pixels;
    pixel_data_size = source_image->pixel_length;
    texture_width = source_image->width;
    texture_height = source_image->height;
    resolved_generation = source_image->generation;
    source_image->dirty_has_rect = 0;
  } else {
    resolved_generation = moonbit_fill_seed_texture_pixels(texture_seed, fallback_pixels);
  }

  WGPUTextureDescriptor texture_desc = {
    .nextInChain = NULL,
    .label = "Payload Texture",
    .usage = WGPUTextureUsage_TextureBinding | WGPUTextureUsage_CopyDst,
    .dimension = WGPUTextureDimension_2D,
    .size = {
      .width = texture_width,
      .height = texture_height,
      .depthOrArrayLayers = 1
    },
    .format = WGPUTextureFormat_RGBA8Unorm,
    .mipLevelCount = 1,
    .sampleCount = 1,
    .viewFormatCount = 0,
    .viewFormats = NULL
  };
  WGPUTexture texture = wgpuDeviceCreateTexture(device, &texture_desc);
  if (texture == NULL) {
    return 0;
  }

  WGPUTexelCopyTextureInfo dst = {
    .texture = texture,
    .mipLevel = 0,
    .origin = { .x = 0, .y = 0, .z = 0 },
    .aspect = WGPUTextureAspect_All
  };
  WGPUTexelCopyBufferLayout layout = {
    .offset = 0,
    .bytesPerRow = texture_width * 4,
    .rowsPerImage = texture_height
  };
  WGPUExtent3D write_size = {
    .width = texture_width,
    .height = texture_height,
    .depthOrArrayLayers = 1
  };
  wgpuQueueWriteTexture(
    queue,
    &dst,
    pixel_data,
    pixel_data_size,
    &layout,
    &write_size
  );

  WGPUTextureViewDescriptor texture_view_desc = {
    .nextInChain = NULL,
    .label = "Payload Texture View",
    .format = WGPUTextureFormat_RGBA8Unorm,
    .dimension = WGPUTextureViewDimension_2D,
    .baseMipLevel = 0,
    .mipLevelCount = 1,
    .baseArrayLayer = 0,
    .arrayLayerCount = 1,
    .aspect = WGPUTextureAspect_All
  };
  WGPUTextureView texture_view = wgpuTextureCreateView(texture, &texture_view_desc);
  if (texture_view == NULL) {
    wgpuTextureRelease(texture);
    return 0;
  }

  WGPUSamplerDescriptor sampler_desc = {
    .nextInChain = NULL,
    .label = "Payload Sampler",
    .addressModeU = WGPUAddressMode_ClampToEdge,
    .addressModeV = WGPUAddressMode_ClampToEdge,
    .addressModeW = WGPUAddressMode_ClampToEdge,
    .magFilter = WGPUFilterMode_Nearest,
    .minFilter = WGPUFilterMode_Nearest,
    .mipmapFilter = WGPUMipmapFilterMode_Linear,
    .lodMinClamp = 0.0f,
    .lodMaxClamp = 32.0f,
    .compare = WGPUCompareFunction_Undefined,
    .maxAnisotropy = 1
  };
  WGPUSampler sampler = wgpuDeviceCreateSampler(device, &sampler_desc);
  if (sampler == NULL) {
    wgpuTextureViewRelease(texture_view);
    wgpuTextureRelease(texture);
    return 0;
  }

  *out_texture = texture;
  *out_texture_view = texture_view;
  *out_sampler = sampler;
  *out_texture_generation = resolved_generation;
  *out_texture_width = texture_width;
  *out_texture_height = texture_height;
  return 1;
}

static uint32_t moonbit_resolve_texture_generation(int32_t texture_seed) {
  moonbit_planned_source_image_entry* source_image =
    moonbit_lookup_planned_source_image_entry(texture_seed, 1);
  if (source_image != NULL &&
      source_image->pixels != NULL &&
      source_image->width > 0 &&
      source_image->height > 0 &&
      source_image->pixel_length >= (size_t)source_image->width * (size_t)source_image->height * 4U) {
    return source_image->generation;
  }
  moonbit_planned_image_palette_entry* palette_entry =
    moonbit_lookup_planned_image_palette_entry(texture_seed, 1);
  if (palette_entry != NULL) {
    return palette_entry->generation;
  }
  return 0U;
}

static size_t moonbit_required_write_data_size(
    uint32_t bytes_per_row,
    uint32_t write_width,
    uint32_t write_height
) {
  if (write_width == 0 || write_height == 0) {
    return 0;
  }
  if (write_height == 1) {
    return (size_t)write_width * 4U;
  }
  return ((size_t)write_height - 1U) * (size_t)bytes_per_row + (size_t)write_width * 4U;
}

static int moonbit_write_texture_region(
    WGPUQueue queue,
    WGPUTexture texture,
    const uint8_t* pixel_data,
    size_t pixel_data_size,
    uint32_t texture_width,
    uint32_t texture_height,
    uint32_t write_x,
    uint32_t write_y,
    uint32_t write_width,
    uint32_t write_height
) {
  if (queue == NULL || texture == NULL || pixel_data == NULL) {
    return 0;
  }
  if (texture_width == 0 || texture_height == 0 || write_width == 0 || write_height == 0) {
    return 0;
  }
  if (write_x + write_width > texture_width || write_y + write_height > texture_height) {
    return 0;
  }
  const uint32_t bytes_per_row = texture_width * 4U;
  const size_t required_size = moonbit_required_write_data_size(
    bytes_per_row,
    write_width,
    write_height
  );
  if (required_size == 0 || pixel_data_size < required_size) {
    return 0;
  }

  WGPUTexelCopyTextureInfo dst = {
    .texture = texture,
    .mipLevel = 0,
    .origin = { .x = write_x, .y = write_y, .z = 0 },
    .aspect = WGPUTextureAspect_All
  };
  WGPUTexelCopyBufferLayout layout = {
    .offset = 0,
    .bytesPerRow = bytes_per_row,
    .rowsPerImage = texture_height
  };
  WGPUExtent3D write_size = {
    .width = write_width,
    .height = write_height,
    .depthOrArrayLayers = 1
  };
  wgpuQueueWriteTexture(
    queue,
    &dst,
    pixel_data,
    required_size,
    &layout,
    &write_size
  );
  return 1;
}

static int moonbit_try_update_cached_seed_texture_resources(
    moonbit_planned_texture_cache_entry* cache_entry,
    WGPUQueue queue,
    int32_t texture_seed,
    uint32_t target_generation
) {
  if (cache_entry == NULL || cache_entry->used == 0 ||
      queue == NULL || cache_entry->texture == NULL ||
      cache_entry->texture_width == 0 || cache_entry->texture_height == 0) {
    return 0;
  }

  moonbit_planned_source_image_entry* source_image =
    moonbit_lookup_planned_source_image_entry(texture_seed, 1);
  if (source_image != NULL &&
      source_image->generation == target_generation &&
      source_image->pixels != NULL &&
      source_image->width > 0 &&
      source_image->height > 0 &&
      source_image->pixel_length >= (size_t)source_image->width * (size_t)source_image->height * 4U &&
      cache_entry->texture_width == source_image->width &&
      cache_entry->texture_height == source_image->height) {
    uint32_t write_x = 0U;
    uint32_t write_y = 0U;
    uint32_t write_width = source_image->width;
    uint32_t write_height = source_image->height;
    const uint8_t* pixel_data = source_image->pixels;
    size_t pixel_data_size = source_image->pixel_length;
    if (source_image->dirty_has_rect != 0 &&
        source_image->dirty_width > 0 &&
        source_image->dirty_height > 0 &&
        source_image->dirty_x + source_image->dirty_width <= source_image->width &&
        source_image->dirty_y + source_image->dirty_height <= source_image->height) {
      write_x = source_image->dirty_x;
      write_y = source_image->dirty_y;
      write_width = source_image->dirty_width;
      write_height = source_image->dirty_height;
      const size_t offset =
        ((size_t)write_y * (size_t)source_image->width + (size_t)write_x) * 4U;
      if (offset >= source_image->pixel_length) {
        return 0;
      }
      pixel_data = source_image->pixels + offset;
      pixel_data_size = source_image->pixel_length - offset;
    }
    if (!moonbit_write_texture_region(
          queue,
          cache_entry->texture,
          pixel_data,
          pixel_data_size,
          source_image->width,
          source_image->height,
          write_x,
          write_y,
          write_width,
          write_height
        )) {
      return 0;
    }
    source_image->dirty_has_rect = 0;
    cache_entry->texture_generation = target_generation;
    cache_entry->stamp = moonbit_next_planned_texture_cache_stamp();
    return 1;
  }

  moonbit_planned_image_palette_entry* palette_entry =
    moonbit_lookup_planned_image_palette_entry(texture_seed, 1);
  if (palette_entry != NULL &&
      palette_entry->generation == target_generation &&
      cache_entry->texture_width == 2U &&
      cache_entry->texture_height == 2U) {
    if (!moonbit_write_texture_region(
          queue,
          cache_entry->texture,
          palette_entry->pixels,
          sizeof(palette_entry->pixels),
          2U,
          2U,
          0U,
          0U,
          2U,
          2U
        )) {
      return 0;
    }
    cache_entry->texture_generation = target_generation;
    cache_entry->stamp = moonbit_next_planned_texture_cache_stamp();
    return 1;
  }

  return 0;
}

static int moonbit_get_or_create_seed_texture_resources(
    WGPUDevice device,
    WGPUQueue queue,
    int32_t texture_seed,
    WGPUTextureView* out_texture_view,
    WGPUSampler* out_sampler,
    uint32_t* out_texture_generation
) {
  if (device == NULL || queue == NULL || out_texture_view == NULL ||
      out_sampler == NULL || out_texture_generation == NULL) {
    return 0;
  }
  *out_texture_view = NULL;
  *out_sampler = NULL;
  *out_texture_generation = 0U;

  const uintptr_t device_key = (uintptr_t)device;
  const int32_t safe_seed = texture_seed < 0 ? 0 : texture_seed;
  const uint32_t safe_generation = moonbit_resolve_texture_generation(safe_seed);
  int empty_index = -1;
  int lru_index = 0;
  uint64_t lru_stamp = UINT64_MAX;
  for (int i = 0; i < MOONBIT_MAX_PLANNED_TEXTURE_CACHE_ENTRIES; i++) {
    moonbit_planned_texture_cache_entry* entry = &g_planned_texture_cache[i];
    if (entry->used == 0) {
      if (empty_index < 0) {
        empty_index = i;
      }
      continue;
    }
    if (entry->stamp < lru_stamp) {
      lru_stamp = entry->stamp;
      lru_index = i;
    }
    if (entry->device_key == device_key &&
        entry->texture_seed == safe_seed &&
        entry->texture_generation == safe_generation) {
      entry->stamp = moonbit_next_planned_texture_cache_stamp();
      *out_texture_view = entry->texture_view;
      *out_sampler = entry->sampler;
      *out_texture_generation = entry->texture_generation;
      return 1;
    }
    if (entry->device_key == device_key &&
        entry->texture_seed == safe_seed &&
        entry->texture_generation != safe_generation) {
      if (moonbit_try_update_cached_seed_texture_resources(
            entry,
            queue,
            safe_seed,
            safe_generation
          )) {
        *out_texture_view = entry->texture_view;
        *out_sampler = entry->sampler;
        *out_texture_generation = entry->texture_generation;
        return 1;
      }
    }
  }

  WGPUTexture texture = NULL;
  WGPUTextureView texture_view = NULL;
  WGPUSampler sampler = NULL;
  uint32_t texture_generation = 0U;
  uint32_t texture_width = 0U;
  uint32_t texture_height = 0U;
  if (!moonbit_create_seed_texture_resources(
        device,
        queue,
        safe_seed,
        &texture,
        &texture_view,
        &sampler,
        &texture_generation,
        &texture_width,
        &texture_height
      )) {
    return 0;
  }

  const int cache_index = empty_index >= 0 ? empty_index : lru_index;
  moonbit_planned_texture_cache_entry* target = &g_planned_texture_cache[cache_index];
  if (target->used != 0) {
    moonbit_clear_planned_bind_group_cache();
    moonbit_release_planned_texture_cache_entry(target);
  }
  target->used = 1;
  target->device_key = device_key;
  target->texture_seed = safe_seed;
  target->texture_generation = texture_generation;
  target->texture_width = texture_width;
  target->texture_height = texture_height;
  target->texture = texture;
  target->texture_view = texture_view;
  target->sampler = sampler;
  target->stamp = moonbit_next_planned_texture_cache_stamp();
  *out_texture_view = target->texture_view;
  *out_sampler = target->sampler;
  *out_texture_generation = target->texture_generation;
  return 1;
}

static WGPUBindGroup moonbit_get_or_create_planned_payload_bind_group(
    WGPUDevice device,
    WGPURenderPipeline pipeline,
    int32_t texture_seed,
    uint32_t texture_generation,
    WGPUTextureView texture_view,
    WGPUSampler sampler
) {
  if (device == NULL || pipeline == NULL || texture_view == NULL || sampler == NULL) {
    return NULL;
  }

  const uintptr_t device_key = (uintptr_t)device;
  const uintptr_t pipeline_key = (uintptr_t)pipeline;
  const int32_t safe_seed = texture_seed < 0 ? 0 : texture_seed;
  const uint32_t safe_generation = texture_generation;
  int empty_index = -1;
  int lru_index = 0;
  uint64_t lru_stamp = UINT64_MAX;
  for (int i = 0; i < MOONBIT_MAX_PLANNED_BIND_GROUP_CACHE_ENTRIES; i++) {
    moonbit_planned_bind_group_cache_entry* entry = &g_planned_bind_group_cache[i];
    if (entry->used == 0) {
      if (empty_index < 0) {
        empty_index = i;
      }
      continue;
    }
    if (entry->stamp < lru_stamp) {
      lru_stamp = entry->stamp;
      lru_index = i;
    }
    if (entry->device_key == device_key &&
        entry->pipeline_key == pipeline_key &&
        entry->texture_seed == safe_seed &&
        entry->texture_generation == safe_generation) {
      entry->stamp = moonbit_next_planned_bind_group_cache_stamp();
      return entry->bind_group;
    }
  }

  WGPUBindGroupLayout bind_group_layout = wgpuRenderPipelineGetBindGroupLayout(
    pipeline,
    0
  );
  if (bind_group_layout == NULL) {
    return NULL;
  }

  WGPUBindGroupEntry entries[2] = {
    {
      .nextInChain = NULL,
      .binding = 0,
      .buffer = NULL,
      .offset = 0,
      .size = 0,
      .sampler = sampler,
      .textureView = NULL
    },
    {
      .nextInChain = NULL,
      .binding = 1,
      .buffer = NULL,
      .offset = 0,
      .size = 0,
      .sampler = NULL,
      .textureView = texture_view
    }
  };
  WGPUBindGroupDescriptor bind_group_desc = {
    .nextInChain = NULL,
    .label = "Payload Bind Group",
    .layout = bind_group_layout,
    .entryCount = 2,
    .entries = entries
  };
  WGPUBindGroup bind_group = wgpuDeviceCreateBindGroup(device, &bind_group_desc);
  wgpuBindGroupLayoutRelease(bind_group_layout);
  if (bind_group == NULL) {
    return NULL;
  }

  const int cache_index = empty_index >= 0 ? empty_index : lru_index;
  moonbit_planned_bind_group_cache_entry* target = &g_planned_bind_group_cache[cache_index];
  if (target->used != 0) {
    moonbit_release_planned_bind_group_cache_entry(target);
  }
  target->used = 1;
  target->device_key = device_key;
  target->pipeline_key = pipeline_key;
  target->texture_seed = safe_seed;
  target->texture_generation = safe_generation;
  target->bind_group = bind_group;
  target->stamp = moonbit_next_planned_bind_group_cache_stamp();
  return target->bind_group;
}

// 色は頂点属性なので、シェーダーは全コマンドで共通。
// fs_main は CPU ラスタライザ (engine/raster) と Web の組み込み 2D シェーダーと同じ
// 「テクセル × 色」。sRGB フォーマットしか無いサーフェスでは、書き込み時の
// エンコードを打ち消すため fs_main_srgb を使う。
static const char* const MOONBIT_PAYLOAD_WGSL =
  "struct VsOut {\n"
  "  @builtin(position) position: vec4f,\n"
  "  @location(0) uv: vec2f,\n"
  "  @location(1) color: vec4f,\n"
  "};\n\n"
  "@group(0) @binding(0) var tex_sampler: sampler;\n"
  "@group(0) @binding(1) var tex: texture_2d<f32>;\n\n"
  "@vertex\n"
  "fn vs_main(\n"
  "  @location(0) position: vec2f,\n"
  "  @location(1) uv: vec2f,\n"
  "  @location(2) color: vec4f,\n"
  ") -> VsOut {\n"
  "  var out: VsOut;\n"
  "  out.position = vec4f(position, 0.0, 1.0);\n"
  "  out.uv = uv;\n"
  "  out.color = color;\n"
  "  return out;\n"
  "}\n\n"
  "@fragment\n"
  "fn fs_main(in: VsOut) -> @location(0) vec4f {\n"
  "  return textureSample(tex, tex_sampler, in.uv) * in.color;\n"
  "}\n\n"
  "@fragment\n"
  "fn fs_main_srgb(in: VsOut) -> @location(0) vec4f {\n"
  "  let c = textureSample(tex, tex_sampler, in.uv) * in.color;\n"
  "  let low = c.rgb / 12.92;\n"
  "  let high = pow((max(c.rgb, vec3f(0.0)) + 0.055) / 1.055, vec3f(2.4));\n"
  "  return vec4f(select(high, low, c.rgb <= vec3f(0.04045)), c.a);\n"
  "}\n";

static int moonbit_is_srgb_format(WGPUTextureFormat format) {
  return format == WGPUTextureFormat_BGRA8UnormSrgb ||
         format == WGPUTextureFormat_RGBA8UnormSrgb;
}

static double moonbit_srgb_to_linear(double value) {
  return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4);
}

static WGPUColor moonbit_target_clear_color(double r, double g, double b, double a) {
  if (moonbit_is_srgb_format(g_configured_surface_format)) {
    r = moonbit_srgb_to_linear(r);
    g = moonbit_srgb_to_linear(g);
    b = moonbit_srgb_to_linear(b);
  }
  return (WGPUColor){ .r = r, .g = g, .b = b, .a = a };
}

// @gfx.BlendFactor::to_int の並び
static WGPUBlendFactor moonbit_decode_blend_factor(int32_t value) {
  switch (value) {
    case 0: return WGPUBlendFactor_Zero;
    case 2: return WGPUBlendFactor_SrcAlpha;
    case 3: return WGPUBlendFactor_OneMinusSrcAlpha;
    case 4: return WGPUBlendFactor_DstAlpha;
    case 5: return WGPUBlendFactor_OneMinusDstAlpha;
    case 6: return WGPUBlendFactor_Src;
    case 7: return WGPUBlendFactor_OneMinusSrc;
    case 8: return WGPUBlendFactor_Dst;
    case 9: return WGPUBlendFactor_OneMinusDst;
    default: return WGPUBlendFactor_One;
  }
}

// @gfx.BlendOperation::to_int の並び
static WGPUBlendOperation moonbit_decode_blend_operation(int32_t value) {
  switch (value) {
    case 1: return WGPUBlendOperation_Subtract;
    case 2: return WGPUBlendOperation_ReverseSubtract;
    case 3: return WGPUBlendOperation_Min;
    case 4: return WGPUBlendOperation_Max;
    default: return WGPUBlendOperation_Add;
  }
}

static WGPUBlendComponent moonbit_decode_blend_component(
    int32_t src_factor,
    int32_t dst_factor,
    int32_t operation
) {
  WGPUBlendComponent component = {
    .operation = moonbit_decode_blend_operation(operation),
    .srcFactor = moonbit_decode_blend_factor(src_factor),
    .dstFactor = moonbit_decode_blend_factor(dst_factor),
  };
  // WebGPU は Min / Max のとき係数 One しか受け付けない
  if (component.operation == WGPUBlendOperation_Min ||
      component.operation == WGPUBlendOperation_Max) {
    component.srcFactor = WGPUBlendFactor_One;
    component.dstFactor = WGPUBlendFactor_One;
  }
  return component;
}

// BlendEquation を 4bit ずつ詰めた整数:
// src_rgb | dst_rgb << 4 | op_rgb << 8 | src_a << 12 | dst_a << 16 | op_a << 20
static WGPUBlendState moonbit_decode_blend_key(int32_t key) {
  WGPUBlendState state = {
    .color = moonbit_decode_blend_component(key & 15, (key >> 4) & 15, (key >> 8) & 15),
    .alpha = moonbit_decode_blend_component((key >> 12) & 15, (key >> 16) & 15, (key >> 20) & 15),
  };
  return state;
}

static WGPURenderPipeline moonbit_create_payload_render_pipeline(
    WGPUDevice device,
    WGPUShaderModule shaderModule,
    WGPUTextureFormat format,
    int32_t blend_key
) {
  WGPUVertexAttribute attributes[3] = {
    {
      .format = WGPUVertexFormat_Float32x2,
      .offset = 0,
      .shaderLocation = 0
    },
    {
      .format = WGPUVertexFormat_Float32x2,
      .offset = sizeof(float) * 2,
      .shaderLocation = 1
    },
    {
      .format = WGPUVertexFormat_Float32x4,
      .offset = sizeof(float) * 4,
      .shaderLocation = 2
    }
  };
  WGPUVertexBufferLayout buffers[1] = {
    {
      .arrayStride = sizeof(moonbit_payload_vertex),
      .stepMode = WGPUVertexStepMode_Vertex,
      .attributeCount = 3,
      .attributes = attributes
    }
  };

  WGPUVertexState vertexState = {
    .module = shaderModule,
    .entryPoint = {.data = "vs_main", .length = 7},
    .constantCount = 0,
    .constants = NULL,
    .bufferCount = 1,
    .buffers = buffers
  };

  WGPUBlendState blend = moonbit_decode_blend_key(blend_key);
  WGPUColorTargetState colorTarget = {
    .format = format,
    .blend = &blend,
    .writeMask = WGPUColorWriteMask_All
  };

  const char* entry_point = moonbit_is_srgb_format(format) ? "fs_main_srgb" : "fs_main";
  WGPUFragmentState fragmentState = {
    .module = shaderModule,
    .entryPoint = {.data = entry_point, .length = strlen(entry_point)},
    .constantCount = 0,
    .constants = NULL,
    .targetCount = 1,
    .targets = &colorTarget
  };

  WGPURenderPipelineDescriptor descriptor = {
    .nextInChain = NULL,
    .label = "Payload Triangle Pipeline",
    .layout = NULL,
    .vertex = vertexState,
    .primitive = {
      .topology = WGPUPrimitiveTopology_TriangleList,
      .stripIndexFormat = WGPUIndexFormat_Undefined,
      .frontFace = WGPUFrontFace_CCW,
      .cullMode = WGPUCullMode_None
    },
    .depthStencil = NULL,
    .multisample = {
      .count = 1,
      .mask = 0xFFFFFFFF,
      .alphaToCoverageEnabled = 0
    },
    .fragment = &fragmentState
  };

  return wgpuDeviceCreateRenderPipeline(device, &descriptor);
}

static WGPURenderPipeline moonbit_get_or_create_planned_payload_pipeline(
    WGPUDevice device,
    WGPUTextureFormat format,
    int32_t blend_key
) {
  if (device == NULL) {
    return NULL;
  }

  const uintptr_t device_key = (uintptr_t)device;
  int empty_index = -1;
  int lru_index = 0;
  uint64_t lru_stamp = UINT64_MAX;
  for (int i = 0; i < MOONBIT_MAX_PLANNED_PIPELINE_CACHE_ENTRIES; i++) {
    moonbit_planned_pipeline_cache_entry* entry = &g_planned_pipeline_cache[i];
    if (entry->used == 0) {
      if (empty_index < 0) {
        empty_index = i;
      }
      continue;
    }
    if (entry->stamp < lru_stamp) {
      lru_stamp = entry->stamp;
      lru_index = i;
    }
    if (entry->device_key == device_key &&
        entry->format == format &&
        entry->blend_key == blend_key) {
      entry->stamp = moonbit_next_planned_pipeline_cache_stamp();
      return entry->pipeline;
    }
  }

  WGPUShaderModule shader =
    moonbit_create_shader_module_from_utf8(device, MOONBIT_PAYLOAD_WGSL);
  if (shader == NULL) {
    return NULL;
  }
  WGPURenderPipeline pipeline = moonbit_create_payload_render_pipeline(
    device,
    shader,
    format,
    blend_key
  );
  if (pipeline == NULL) {
    wgpuShaderModuleRelease(shader);
    return NULL;
  }
  g_planned_pipeline_create_count += 1;

  const int cache_index = empty_index >= 0 ? empty_index : lru_index;
  moonbit_planned_pipeline_cache_entry* target = &g_planned_pipeline_cache[cache_index];
  if (target->used != 0) {
    moonbit_clear_planned_bind_group_cache();
    moonbit_release_planned_pipeline_cache_entry(target);
  }
  target->used = 1;
  target->device_key = device_key;
  target->format = format;
  target->blend_key = blend_key;
  target->shader = shader;
  target->pipeline = pipeline;
  target->stamp = moonbit_next_planned_pipeline_cache_stamp();
  return target->pipeline;
}

// ===============================
// Offscreen Target Management
// ===============================

void moonbit_register_offscreen_target(int32_t image_id, int32_t width, int32_t height) {
  if (image_id <= 0 || width <= 0 || height <= 0) return;

  // Check if already registered with same dimensions
  moonbit_offscreen_target* existing = moonbit_find_offscreen_target(image_id);
  if (existing != NULL) {
    if ((int32_t)existing->width == width && (int32_t)existing->height == height) {
      return; // Already registered with same size
    }
    // Destroy old resources
    if (existing->view != NULL) {
      wgpuTextureViewRelease(existing->view);
      existing->view = NULL;
    }
    if (existing->texture != NULL) {
      wgpuTextureRelease(existing->texture);
      existing->texture = NULL;
    }
    existing->used = 0;
  }

  // Find free slot
  moonbit_offscreen_target* target = NULL;
  for (int i = 0; i < MOONBIT_MAX_OFFSCREEN_TARGETS; i++) {
    if (!g_offscreen_targets[i].used) {
      target = &g_offscreen_targets[i];
      break;
    }
  }
  if (target == NULL) return; // No free slots

  target->used = 1;
  target->image_id = image_id;
  target->width = (uint32_t)width;
  target->height = (uint32_t)height;
  target->texture = NULL;
  target->view = NULL;
  // Note: actual GPU texture creation is deferred to rendering time when device is available
}

void moonbit_clear_offscreen_targets(void) {
  for (int i = 0; i < MOONBIT_MAX_OFFSCREEN_TARGETS; i++) {
    if (g_offscreen_targets[i].used) {
      if (g_offscreen_targets[i].view != NULL) {
        wgpuTextureViewRelease(g_offscreen_targets[i].view);
      }
      if (g_offscreen_targets[i].texture != NULL) {
        wgpuTextureRelease(g_offscreen_targets[i].texture);
      }
    }
    memset(&g_offscreen_targets[i], 0, sizeof(moonbit_offscreen_target));
  }
}

static void moonbit_ensure_offscreen_gpu_texture(
    WGPUDevice device,
    moonbit_offscreen_target* target
) {
  if (target == NULL || device == NULL || !target->used) return;
  if (target->texture != NULL) return; // Already created

  WGPUTextureDescriptor texDesc = {
    .nextInChain = NULL,
    .label = "Offscreen Target",
    .usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_TextureBinding | WGPUTextureUsage_CopySrc,
    .dimension = WGPUTextureDimension_2D,
    .size = { .width = target->width, .height = target->height, .depthOrArrayLayers = 1 },
    .format = g_configured_surface_format,
    .mipLevelCount = 1,
    .sampleCount = 1,
    .viewFormatCount = 0,
    .viewFormats = NULL,
  };
  target->texture = wgpuDeviceCreateTexture(device, &texDesc);
  if (target->texture != NULL) {
    WGPUTextureViewDescriptor viewDesc = {
      .nextInChain = NULL,
      .label = "Offscreen Target View",
      .format = WGPUTextureFormat_Undefined,
      .dimension = WGPUTextureViewDimension_2D,
      .baseMipLevel = 0,
      .mipLevelCount = 1,
      .baseArrayLayer = 0,
      .arrayLayerCount = 1,
      .aspect = WGPUTextureAspect_All,
    };
    target->view = wgpuTextureCreateView(target->texture, &viewDesc);
  }
}

// ===============================
// Rendering
// ===============================

// 記録した描画を GPU へ渡しきれなかった。欠けた画面を完成品として
// 読ませないため、そのフレームの読み戻しを無効にする。
static int g_draw_plan_incomplete = 0;
static int g_last_frame_incomplete = 0;

int32_t moonbit_last_frame_incomplete(void) {
  return g_last_frame_incomplete;
}

// 容量が足りなければ倍々で伸ばす。失敗したら元の領域は残し 0 を返す。
static int moonbit_reserve_plan_array(
    void** data,
    uint32_t* capacity,
    uint64_t required,
    size_t element_size
) {
  if (required <= *capacity) {
    return 1;
  }
  if (required > INT32_MAX) {
    return 0;
  }
  uint64_t next = *capacity == 0 ? 256U : *capacity;
  while (next < required) {
    next *= 2U;
  }
  void* grown = realloc(*data, (size_t)next * element_size);
  if (grown == NULL) {
    return 0;
  }
  *data = grown;
  *capacity = (uint32_t)next;
  return 1;
}

static int moonbit_reserve_draw_plan(
    uint32_t extra_vertices,
    uint32_t extra_indices,
    uint32_t extra_batches
) {
  moonbit_draw_plan* plan = &g_draw_plan;
  if (moonbit_reserve_plan_array(
        (void**)&plan->vertices, &plan->vertex_capacity,
        (uint64_t)plan->vertex_count + extra_vertices, sizeof(moonbit_payload_vertex)) &&
      moonbit_reserve_plan_array(
        (void**)&plan->indices, &plan->index_capacity,
        (uint64_t)plan->index_count + extra_indices, sizeof(uint32_t)) &&
      moonbit_reserve_plan_array(
        (void**)&plan->batches, &plan->batch_capacity,
        (uint64_t)plan->batch_count + extra_batches, sizeof(moonbit_draw_batch))) {
    return 1;
  }
  fprintf(stderr, "[ERROR] draw plan allocation failed; geometry dropped\n");
  g_draw_plan_incomplete = 1;
  return 0;
}

void moonbit_reset_planned_draw_queue(void) {
  g_draw_plan_incomplete = 0;
  g_draw_plan.vertex_count = 0;
  g_draw_plan.index_count = 0;
  g_draw_plan.batch_count = 0;
}

// フレーム全体をまとめて受け取る。頂点は 8 float、バッチは 6 int の固定並び。
// インデックスは渡された頂点列の先頭からの番号で、範囲内であることは
// 呼び出し側 (draw_plan.mbt) が保証する。
void moonbit_stage_draw_plan(
    const float* vertices,
    int32_t vertex_count,
    const int32_t* indices,
    int32_t index_count,
    const int32_t* batches,
    int32_t batch_count
) {
  if (vertex_count < 0 || index_count < 0 || batch_count <= 0) {
    return;
  }
  if (!moonbit_reserve_draw_plan(
        (uint32_t)vertex_count, (uint32_t)index_count, (uint32_t)batch_count)) {
    return;
  }
  moonbit_draw_plan* plan = &g_draw_plan;
  const uint32_t base_vertex = plan->vertex_count;
  const uint32_t base_index = plan->index_count;
  memcpy(
    plan->vertices + base_vertex, vertices,
    (size_t)vertex_count * sizeof(moonbit_payload_vertex));
  for (int32_t i = 0; i < index_count; i++) {
    plan->indices[base_index + (uint32_t)i] = base_vertex + (uint32_t)indices[i];
  }
  for (int32_t i = 0; i < batch_count; i++) {
    const int32_t* source = batches + (size_t)i * MOONBIT_DRAW_BATCH_INTS;
    moonbit_draw_batch* batch = &plan->batches[plan->batch_count + (uint32_t)i];
    batch->kind = source[0];
    batch->first_index = (int32_t)base_index + source[1];
    batch->count = source[2];
    batch->texture_seed = source[3];
    batch->blend_key = source[4];
    batch->dst_image_id = source[5];
  }
  plan->vertex_count += (uint32_t)vertex_count;
  plan->index_count += (uint32_t)index_count;
  plan->batch_count += (uint32_t)batch_count;
}

// 三角形を 1 つずつ積む互換 API。まとまった描画は moonbit_stage_draw_plan を使う。
void moonbit_push_planned_draw_command(
    int32_t draw_calls,
    int32_t has_triangle_payload,
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
    double au,
    double av,
    double bu,
    double bv,
    double cu,
    double cv,
    double uniform_r,
    double uniform_g,
    double uniform_b,
    double uniform_a,
    int32_t texture_seed,
    int32_t dst_image_id
) {
  const int32_t repeat = draw_calls <= 0 ? 1 : draw_calls;
  const float r = (float)uniform_r;
  const float g = (float)uniform_g;
  const float b = (float)uniform_b;
  const float a = (float)uniform_a;
  const moonbit_payload_vertex vertices[3] = {
    { (float)ax, (float)ay, (float)au, (float)av, r, g, b, a },
    { (float)bx, (float)by, (float)bu, (float)bv, r, g, b, a },
    { (float)cx, (float)cy, (float)cu, (float)cv, r, g, b, a },
  };
  const int32_t indices[3] = { 0, 1, 2 };
  const int32_t batch[MOONBIT_DRAW_BATCH_INTS] = {
    has_triangle_payload != 0 ? MOONBIT_BATCH_GEOMETRY : MOONBIT_BATCH_BUILTIN,
    0,
    has_triangle_payload != 0 ? 3 : repeat,
    texture_seed < 0 ? 0 : texture_seed,
    MOONBIT_BLEND_KEY_ALPHA,
    dst_image_id
  };
  if (has_triangle_payload == 0) {
    moonbit_stage_draw_plan((const float*)vertices, 0, indices, 0, batch, 1);
    return;
  }
  for (int32_t i = 0; i < repeat; i++) {
    moonbit_stage_draw_plan((const float*)vertices, 3, indices, 3, batch, 1);
  }
}

static int moonbit_upload_plan_buffer(
    WGPUDevice device,
    WGPUQueue queue,
    WGPUBuffer* buffer,
    uint64_t* buffer_size,
    WGPUBufferUsage usage,
    const char* label,
    const void* data,
    uint64_t data_size
) {
  if (*buffer == NULL || *buffer_size < data_size) {
    uint64_t next_size = *buffer_size == 0 ? 65536U : *buffer_size;
    while (next_size < data_size) {
      next_size *= 2U;
    }
    // 倍々にした端数だけで maxBufferSize を越えないようにする
    WGPULimits limits = {0};
    if (wgpuDeviceGetLimits(device, &limits) == WGPUStatus_Success) {
      if (data_size > limits.maxBufferSize) {
        fprintf(stderr, "[ERROR] %s needs %llu bytes, device limit is %llu\n",
                label, (unsigned long long)data_size,
                (unsigned long long)limits.maxBufferSize);
        return 0;
      }
      if (next_size > limits.maxBufferSize) {
        next_size = data_size;
      }
    }
    if (*buffer != NULL) {
      wgpuBufferRelease(*buffer);
      *buffer = NULL;
      *buffer_size = 0;
    }
    WGPUBufferDescriptor descriptor = {
      .nextInChain = NULL,
      .label = { .data = label, .length = strlen(label) },
      .usage = usage | WGPUBufferUsage_CopyDst,
      .size = next_size,
      .mappedAtCreation = 0
    };
    *buffer = wgpuDeviceCreateBuffer(device, &descriptor);
    if (*buffer == NULL) {
      return 0;
    }
    *buffer_size = next_size;
  }
  wgpuQueueWriteBuffer(queue, *buffer, 0, data, (size_t)data_size);
  return 1;
}

static int moonbit_upload_draw_plan(WGPUDevice device, WGPUQueue queue) {
  const moonbit_draw_plan* plan = &g_draw_plan;
  if (plan->vertex_count == 0 || plan->index_count == 0) {
    return 0;
  }
  const int uploaded = moonbit_upload_plan_buffer(
           device, queue, &g_plan_vertex_buffer, &g_plan_vertex_buffer_size,
           WGPUBufferUsage_Vertex, "Draw Plan Vertex Buffer", plan->vertices,
           (uint64_t)plan->vertex_count * sizeof(moonbit_payload_vertex)) &&
         moonbit_upload_plan_buffer(
           device, queue, &g_plan_index_buffer, &g_plan_index_buffer_size,
           WGPUBufferUsage_Index, "Draw Plan Index Buffer", plan->indices,
           (uint64_t)plan->index_count * sizeof(uint32_t));
  if (!uploaded) {
    g_draw_plan_incomplete = 1;
  }
  return uploaded;
}

// 続くバッチが同じ状態で、インデックスも連続していれば 1 回の描画にまとめる。
static int moonbit_can_merge_batches(
    const moonbit_draw_batch* first,
    int32_t merged_count,
    const moonbit_draw_batch* next
) {
  return next->kind == MOONBIT_BATCH_GEOMETRY &&
         next->first_index == first->first_index + merged_count &&
         next->texture_seed == first->texture_seed &&
         next->blend_key == first->blend_key;
}

static void moonbit_draw_geometry(
    WGPUDevice device,
    WGPUQueue queue,
    WGPURenderPassEncoder pass,
    const moonbit_draw_batch* batch,
    int32_t index_count
) {
  WGPURenderPipeline pipeline = moonbit_get_or_create_planned_payload_pipeline(
    device, g_configured_surface_format, batch->blend_key);
  if (pipeline == NULL) {
    return;
  }
  WGPUTextureView texture_view = NULL;
  WGPUSampler sampler = NULL;
  uint32_t texture_generation = 0U;
  if (!moonbit_get_or_create_seed_texture_resources(
        device, queue, batch->texture_seed,
        &texture_view, &sampler, &texture_generation)) {
    return;
  }
  WGPUBindGroup bind_group = moonbit_get_or_create_planned_payload_bind_group(
    device, pipeline, batch->texture_seed, texture_generation, texture_view, sampler);
  if (bind_group == NULL) {
    return;
  }
  wgpuRenderPassEncoderSetPipeline(pass, pipeline);
  wgpuRenderPassEncoderSetBindGroup(pass, 0, bind_group, 0, NULL);
  wgpuRenderPassEncoderDrawIndexed(
    pass, (uint32_t)index_count, 1, (uint32_t)batch->first_index, 0, 0);
}

// batches[start, end) を 1 つのレンダーパスで描く。
static void moonbit_encode_batches(
    WGPUDevice device,
    WGPUQueue queue,
    WGPURenderPassEncoder pass,
    WGPURenderPipeline builtin_pipeline,
    int geometry_ready,
    uint32_t start,
    uint32_t end
) {
  if (geometry_ready) {
    wgpuRenderPassEncoderSetVertexBuffer(
      pass, 0, g_plan_vertex_buffer, 0,
      (uint64_t)g_draw_plan.vertex_count * sizeof(moonbit_payload_vertex));
    wgpuRenderPassEncoderSetIndexBuffer(
      pass, g_plan_index_buffer, WGPUIndexFormat_Uint32, 0,
      (uint64_t)g_draw_plan.index_count * sizeof(uint32_t));
  }
  uint32_t cursor = start;
  while (cursor < end) {
    const moonbit_draw_batch* batch = &g_draw_plan.batches[cursor++];
    if (batch->kind == MOONBIT_BATCH_BUILTIN) {
      wgpuRenderPassEncoderSetPipeline(pass, builtin_pipeline);
      for (int32_t i = 0; i < batch->count; i++) {
        wgpuRenderPassEncoderDraw(pass, 3, 1, 0, 0);
      }
      continue;
    }
    if (!geometry_ready || batch->count <= 0) {
      continue;
    }
    int32_t index_count = batch->count;
    while (cursor < end &&
           moonbit_can_merge_batches(batch, index_count, &g_draw_plan.batches[cursor])) {
      index_count += g_draw_plan.batches[cursor++].count;
    }
    moonbit_draw_geometry(device, queue, pass, batch, index_count);
  }
}

// 同じ出力先 (画面は 0 以下をひとまとめ) が続く範囲の終わりを返す。
static uint32_t moonbit_batch_target_end(uint32_t start) {
  const moonbit_draw_batch* batches = g_draw_plan.batches;
  const int32_t target = batches[start].dst_image_id;
  uint32_t end = start + 1;
  while (end < g_draw_plan.batch_count &&
         (batches[end].dst_image_id == target ||
          (target <= 0 && batches[end].dst_image_id <= 0))) {
    end++;
  }
  return end;
}

static WGPURenderPassEncoder moonbit_begin_color_pass(
    WGPUCommandEncoder encoder,
    WGPUTextureView view,
    WGPULoadOp load_op,
    WGPUColor clear_value
) {
  WGPURenderPassColorAttachment attachment = {
    .view = view,
    .depthSlice = WGPU_DEPTH_SLICE_UNDEFINED,
    .resolveTarget = NULL,
    .loadOp = load_op,
    .storeOp = WGPUStoreOp_Store,
    .clearValue = clear_value
  };
  WGPURenderPassDescriptor descriptor = {
    .nextInChain = NULL,
    .label = "Render Pass",
    .colorAttachmentCount = 1,
    .colorAttachments = &attachment,
    .depthStencilAttachment = NULL,
    .occlusionQuerySet = NULL,
    .timestampWrites = NULL
  };
  return wgpuCommandEncoderBeginRenderPass(encoder, &descriptor);
}

void moonbit_render_frame_with_staged_plan(
    WGPUSurface surface,
    WGPUDevice device,
    WGPUQueue queue,
    WGPURenderPipeline pipeline,
    double clear_r,
    double clear_g,
    double clear_b,
    double clear_a
) {
  WGPUSurfaceTexture surfaceTexture;
  wgpuSurfaceGetCurrentTexture(surface, &surfaceTexture);

  if (surfaceTexture.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal &&
      surfaceTexture.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal) {
    printf("[ERROR] Failed to get surface texture: status=%d\n", surfaceTexture.status);
    moonbit_reset_planned_draw_queue();
    return;
  }

  WGPUTextureViewDescriptor viewDesc = {
    .nextInChain = NULL,
    .label = "Surface Texture View",
    .format = WGPUTextureFormat_Undefined,
    .dimension = WGPUTextureViewDimension_2D,
    .baseMipLevel = 0,
    .mipLevelCount = 1,
    .baseArrayLayer = 0,
    .arrayLayerCount = 1,
    .aspect = WGPUTextureAspect_All
  };
  WGPUTextureView view = wgpuTextureCreateView(surfaceTexture.texture, &viewDesc);

  WGPUCommandEncoderDescriptor encoderDesc = {
    .nextInChain = NULL,
    .label = "Command Encoder"
  };
  WGPUCommandEncoder encoder = wgpuDeviceCreateCommandEncoder(device, &encoderDesc);

  const int geometry_ready = moonbit_upload_draw_plan(device, queue);
  const uint32_t batch_count = g_draw_plan.batch_count;

  // オフスクリーンを先に描き、最後に画面へ描く
  for (uint32_t start = 0; start < batch_count;) {
    const uint32_t end = moonbit_batch_target_end(start);
    const int32_t target_id = g_draw_plan.batches[start].dst_image_id;
    if (target_id > 0) {
      moonbit_offscreen_target* target = moonbit_find_offscreen_target(target_id);
      moonbit_ensure_offscreen_gpu_texture(device, target);
      if (target != NULL && target->view != NULL) {
        WGPURenderPassEncoder pass = moonbit_begin_color_pass(
          encoder, target->view, WGPULoadOp_Load, (WGPUColor){0});
        moonbit_encode_batches(device, queue, pass, pipeline, geometry_ready, start, end);
        wgpuRenderPassEncoderEnd(pass);
        wgpuRenderPassEncoderRelease(pass);
      }
    }
    start = end;
  }

  WGPURenderPassEncoder pass = moonbit_begin_color_pass(
    encoder, view, WGPULoadOp_Clear,
    moonbit_target_clear_color(clear_r, clear_g, clear_b, clear_a));
  for (uint32_t start = 0; start < batch_count;) {
    const uint32_t end = moonbit_batch_target_end(start);
    if (g_draw_plan.batches[start].dst_image_id <= 0) {
      moonbit_encode_batches(device, queue, pass, pipeline, geometry_ready, start, end);
    }
    start = end;
  }
  wgpuRenderPassEncoderEnd(pass);
  wgpuRenderPassEncoderRelease(pass);

  // GPU 内のコピーだけを積む。同期待ちは実際に読まれたときに
  // moonbit_readback_resolve が行う。
  moonbit_readback_encode_copy(
    device, encoder, surfaceTexture.texture,
    wgpuTextureGetWidth(surfaceTexture.texture),
    wgpuTextureGetHeight(surfaceTexture.texture));
  g_last_frame_incomplete = g_draw_plan_incomplete;
  if (g_draw_plan_incomplete) {
    g_readback_pending = 0;
    g_readback_valid = 0;
  }

  WGPUCommandBufferDescriptor cmdBufferDesc = {
    .nextInChain = NULL,
    .label = "Command Buffer"
  };
  WGPUCommandBuffer cmdBuffer = wgpuCommandEncoderFinish(encoder, &cmdBufferDesc);
  wgpuQueueSubmit(queue, 1, &cmdBuffer);

  wgpuCommandBufferRelease(cmdBuffer);
  wgpuCommandEncoderRelease(encoder);
  wgpuTextureViewRelease(view);

  wgpuSurfacePresent(surface);
  wgpuTextureRelease(surfaceTexture.texture);
  moonbit_reset_planned_draw_queue();
}

void moonbit_render_frame_with_plan_payload(
    WGPUSurface surface,
    WGPUDevice device,
    WGPUQueue queue,
    WGPURenderPipeline pipeline,
    double clear_r,
    double clear_g,
    double clear_b,
    double clear_a,
    int32_t draw_calls,
    int32_t has_triangle_payload,
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
    double au,
    double av,
    double bu,
    double bv,
    double cu,
    double cv,
    double uniform_r,
    double uniform_g,
    double uniform_b,
    double uniform_a,
    int32_t texture_seed
) {
  moonbit_reset_planned_draw_queue();
  if (draw_calls > 0) {
    moonbit_push_planned_draw_command(
      draw_calls, has_triangle_payload,
      ax, ay, bx, by, cx, cy, au, av, bu, bv, cu, cv,
      uniform_r, uniform_g, uniform_b, uniform_a, texture_seed, 0);
  }
  moonbit_render_frame_with_staged_plan(
    surface, device, queue, pipeline, clear_r, clear_g, clear_b, clear_a);
}

// 1フレーム描画（clear 色・draw 回数を指定）
void moonbit_render_frame_with_plan(
    WGPUSurface surface,
    WGPUDevice device,
    WGPUQueue queue,
    WGPURenderPipeline pipeline,
    double clear_r,
    double clear_g,
    double clear_b,
    double clear_a,
    int32_t draw_calls
) {
  moonbit_render_frame_with_plan_payload(
    surface, device, queue, pipeline, clear_r, clear_g, clear_b, clear_a,
    draw_calls, 0,
    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    1.0, 1.0, 1.0, 1.0, 0);
}

// 1フレーム描画（後方互換 API）
void moonbit_render_frame(
    WGPUSurface surface,
    WGPUDevice device,
    WGPUQueue queue,
    WGPURenderPipeline pipeline
) {
  moonbit_render_frame_with_plan(
    surface, device, queue, pipeline, 0.1, 0.2, 0.3, 1.0, 1);
}

// ===============================
// Readback: texture → buffer copy
// ===============================

static uint32_t readback_bytes_per_row(uint32_t width) {
  // wgpu requires 256-byte alignment for buffer copy
  uint32_t unaligned = width * 4;
  return (unaligned + 255) & ~255u;
}

typedef struct { int done; WGPUMapAsyncStatus status; } ReadbackMapCtx;

static void moonbit_readback_map_callback(WGPUMapAsyncStatus status, WGPUStringView message, void* userdata1, void* userdata2) {
  (void)message;
  (void)userdata2;
  ReadbackMapCtx* ctx = (ReadbackMapCtx*)userdata1;
  ctx->status = status;
  ctx->done = 1;
}

// Phase 1: Encode texture→buffer copy into the given command encoder.
// Must be called BEFORE wgpuCommandEncoderFinish.
static void moonbit_readback_encode_copy(
    WGPUDevice device,
    WGPUCommandEncoder encoder,
    WGPUTexture surface_texture,
    uint32_t tex_width,
    uint32_t tex_height
) {
  // 前のフレームの内容はここで無効になる
  g_readback_valid = 0;
  g_readback_pending = 0;
  if (device == NULL || encoder == NULL || surface_texture == NULL) {
    return;
  }
  if (tex_width == 0 || tex_height == 0) {
    return;
  }

  uint32_t bpr = readback_bytes_per_row(tex_width);
  uint64_t buffer_size = (uint64_t)bpr * tex_height;

  // (Re)create buffer if size changed
  if (g_readback_buffer == NULL || g_readback_device != device ||
      g_readback_width != tex_width || g_readback_height != tex_height) {
    if (g_readback_buffer != NULL) {
      wgpuBufferRelease(g_readback_buffer);
      g_readback_buffer = NULL;
    }
    WGPUBufferDescriptor buf_desc = {
      .nextInChain = NULL,
      .label = "Readback Buffer",
      .usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead,
      .size = buffer_size,
      .mappedAtCreation = 0,
    };
    g_readback_buffer = wgpuDeviceCreateBuffer(device, &buf_desc);
    g_readback_width = tex_width;
    g_readback_height = tex_height;
  }
  if (g_readback_buffer == NULL) {
    return;
  }

  WGPUTexelCopyTextureInfo src_info = {
    .texture = surface_texture,
    .mipLevel = 0,
    .origin = { .x = 0, .y = 0, .z = 0 },
    .aspect = WGPUTextureAspect_All,
  };
  WGPUTexelCopyBufferInfo dst_info = {
    .buffer = g_readback_buffer,
    .layout = {
      .offset = 0,
      .bytesPerRow = bpr,
      .rowsPerImage = tex_height,
    },
  };
  WGPUExtent3D copy_size = {
    .width = tex_width,
    .height = tex_height,
    .depthOrArrayLayers = 1,
  };
  wgpuCommandEncoderCopyTextureToBuffer(encoder, &src_info, &dst_info, &copy_size);
  const WGPUTextureFormat format = wgpuTextureGetFormat(surface_texture);
  g_readback_is_rgba = format == WGPUTextureFormat_RGBA8Unorm ||
                       format == WGPUTextureFormat_RGBA8UnormSrgb;
  g_readback_device = device;
  g_readback_pending = 1;
}

// Phase 2: After queue submit, synchronously map the readback buffer
// and copy it into g_readback_data as RGBA.
static void moonbit_readback_map_and_read(WGPUDevice device) {
  if (device == NULL || g_readback_buffer == NULL) {
    g_readback_valid = 0;
    return;
  }

  uint32_t bpr = readback_bytes_per_row(g_readback_width);
  uint64_t buffer_size = (uint64_t)bpr * g_readback_height;

  // Synchronous poll to finish all GPU work
  wgpuDevicePoll(device, 1, NULL);

  // Map buffer
  ReadbackMapCtx map_ctx = { .done = 0, .status = WGPUMapAsyncStatus_Unknown };
  WGPUBufferMapCallbackInfo map_cb_info = {
    .nextInChain = NULL,
    .mode = WGPUCallbackMode_AllowSpontaneous,
    .callback = moonbit_readback_map_callback,
    .userdata1 = &map_ctx,
    .userdata2 = NULL,
  };
  wgpuBufferMapAsync(g_readback_buffer, WGPUMapMode_Read, 0, buffer_size, map_cb_info);
  while (!map_ctx.done) {
    wgpuDevicePoll(device, 1, NULL);
  }

  if (map_ctx.status != WGPUMapAsyncStatus_Success) {
    g_readback_valid = 0;
    return;
  }

  const uint8_t* mapped = (const uint8_t*)wgpuBufferGetConstMappedRange(g_readback_buffer, 0, buffer_size);
  if (mapped == NULL) {
    wgpuBufferUnmap(g_readback_buffer);
    g_readback_valid = 0;
    return;
  }

  // Allocate/reallocate RGBA output
  uint32_t rgba_size = g_readback_width * g_readback_height * 4;
  if (g_readback_data != NULL) {
    free(g_readback_data);
  }
  g_readback_data = (uint8_t*)malloc(rgba_size);
  if (g_readback_data == NULL) {
    wgpuBufferUnmap(g_readback_buffer);
    g_readback_valid = 0;
    return;
  }

  // Copy as RGBA (swizzle when the texture is BGRA)
  const int red = g_readback_is_rgba ? 0 : 2;
  for (uint32_t row = 0; row < g_readback_height; row++) {
    const uint8_t* src_row = mapped + row * bpr;
    uint8_t* dst_row = g_readback_data + row * g_readback_width * 4;
    for (uint32_t col = 0; col < g_readback_width; col++) {
      dst_row[col * 4 + 0] = src_row[col * 4 + red];
      dst_row[col * 4 + 1] = src_row[col * 4 + 1];
      dst_row[col * 4 + 2] = src_row[col * 4 + 2 - red];
      dst_row[col * 4 + 3] = src_row[col * 4 + 3];
    }
  }

  wgpuBufferUnmap(g_readback_buffer);
  g_readback_valid = 1;
}

// 未読のフレームがあればここで初めて GPU を待って読む。同じフレームの 2 回目以降は待たない。
static int32_t moonbit_readback_resolve(void) {
  if (g_readback_pending != 0) {
    g_readback_pending = 0;
    g_readback_resolve_count += 1;
    moonbit_readback_map_and_read(g_readback_device);
  }
  return g_readback_valid;
}

// GPU を待った回数。読まない限り増えないことをテストで見る。
int32_t moonbit_readback_resolve_count(void) {
  return g_readback_resolve_count;
}

// デバイスを解放する前に呼ぶ。最後のフレームは解放後も読めるように残す。
void moonbit_release_readback(void) {
  moonbit_readback_resolve();
  if (g_readback_buffer != NULL) {
    wgpuBufferRelease(g_readback_buffer);
    g_readback_buffer = NULL;
  }
  g_readback_device = NULL;
}

static int32_t moonbit_readback_copy_texture_now(
    WGPUDevice device,
    WGPUQueue queue,
    WGPUTexture texture,
    uint32_t tex_width,
    uint32_t tex_height
) {
  if (device == NULL || queue == NULL || texture == NULL) {
    g_readback_valid = 0;
    return 0;
  }
  if (tex_width == 0 || tex_height == 0) {
    g_readback_valid = 0;
    return 0;
  }

  WGPUCommandEncoderDescriptor encoderDesc = {
    .nextInChain = NULL,
    .label = "Standalone Readback Encoder"
  };
  WGPUCommandEncoder encoder = wgpuDeviceCreateCommandEncoder(device, &encoderDesc);
  if (encoder == NULL) {
    g_readback_valid = 0;
    return 0;
  }

  moonbit_readback_encode_copy(device, encoder, texture, tex_width, tex_height);

  WGPUCommandBufferDescriptor cmdBufferDesc = {
    .nextInChain = NULL,
    .label = "Standalone Readback Buffer"
  };
  WGPUCommandBuffer cmdBuffer = wgpuCommandEncoderFinish(encoder, &cmdBufferDesc);
  if (cmdBuffer == NULL) {
    wgpuCommandEncoderRelease(encoder);
    g_readback_valid = 0;
    return 0;
  }

  wgpuQueueSubmit(queue, 1, &cmdBuffer);
  moonbit_readback_resolve();

  wgpuCommandBufferRelease(cmdBuffer);
  wgpuCommandEncoderRelease(encoder);
  return g_readback_valid;
}

// FFI: readback query functions
int32_t moonbit_read_pixels_available(void) {
  return moonbit_readback_resolve();
}

int32_t moonbit_read_pixels_width(void) {
  return moonbit_readback_resolve() ? (int32_t)g_readback_width : 0;
}

int32_t moonbit_read_pixels_height(void) {
  return moonbit_readback_resolve() ? (int32_t)g_readback_height : 0;
}

int32_t moonbit_read_pixels_channel(int32_t offset) {
  if (!moonbit_readback_resolve() || g_readback_data == NULL || offset < 0) {
    return 0;
  }
  uint32_t rgba_size = g_readback_width * g_readback_height * 4;
  if ((uint32_t)offset >= rgba_size) {
    return 0;
  }
  return (int32_t)g_readback_data[offset];
}

// BMP writer: save readback RGBA data to a BMP file
int32_t moonbit_write_readback_bmp(uint16_t* path_utf16) {
  if (!moonbit_readback_resolve() || g_readback_data == NULL || path_utf16 == NULL) {
    return 0;
  }

  // UTF-16 to UTF-8 (ASCII range)
  char path[1024] = {0};
  int i = 0;
  while (i < 1023 && path_utf16[i] != 0) {
    if (path_utf16[i] < 0x80) {
      path[i] = (char)path_utf16[i];
    } else {
      path[i] = '_';
    }
    i++;
  }
  path[i] = '\0';

  uint32_t w = g_readback_width;
  uint32_t h = g_readback_height;
  uint32_t row_stride = (w * 3 + 3) & ~3u; // BMP rows are 4-byte aligned
  uint32_t pixel_data_size = row_stride * h;
  uint32_t file_size = 54 + pixel_data_size;

  FILE* f = fopen(path, "wb");
  if (f == NULL) {
    return 0;
  }

  // BMP header (14 bytes)
  uint8_t header[54] = {0};
  header[0] = 'B'; header[1] = 'M';
  header[2] = (uint8_t)(file_size);
  header[3] = (uint8_t)(file_size >> 8);
  header[4] = (uint8_t)(file_size >> 16);
  header[5] = (uint8_t)(file_size >> 24);
  header[10] = 54; // pixel data offset

  // DIB header (40 bytes)
  header[14] = 40; // DIB header size
  header[18] = (uint8_t)(w);
  header[19] = (uint8_t)(w >> 8);
  header[20] = (uint8_t)(w >> 16);
  header[21] = (uint8_t)(w >> 24);
  header[22] = (uint8_t)(h);
  header[23] = (uint8_t)(h >> 8);
  header[24] = (uint8_t)(h >> 16);
  header[25] = (uint8_t)(h >> 24);
  header[26] = 1;  // color planes
  header[28] = 24; // bits per pixel
  header[34] = (uint8_t)(pixel_data_size);
  header[35] = (uint8_t)(pixel_data_size >> 8);
  header[36] = (uint8_t)(pixel_data_size >> 16);
  header[37] = (uint8_t)(pixel_data_size >> 24);

  fwrite(header, 1, 54, f);

  // BMP stores rows bottom-to-top, BGR order
  uint8_t* row_buf = (uint8_t*)malloc(row_stride);
  if (row_buf == NULL) {
    fclose(f);
    return 0;
  }
  memset(row_buf, 0, row_stride);

  // g_readback_data is already RGBA (BGRA→RGBA swizzle done in readback).
  // BMP stores pixels in BGR order, so swap R and B channels.
  for (uint32_t y = 0; y < h; y++) {
    const uint8_t* src_row = g_readback_data + (h - 1 - y) * w * 4;
    for (uint32_t x = 0; x < w; x++) {
      row_buf[x * 3 + 0] = src_row[x * 4 + 2]; // BMP B ← RGBA B
      row_buf[x * 3 + 1] = src_row[x * 4 + 1]; // BMP G ← RGBA G
      row_buf[x * 3 + 2] = src_row[x * 4 + 0]; // BMP R ← RGBA R
    }
    fwrite(row_buf, 1, row_stride, f);
  }

  free(row_buf);
  fclose(f);
  return 1;
}

int32_t moonbit_capture_offscreen_target_readback(int32_t image_id) {
  if (image_id <= 0 || g_device == NULL) {
    g_readback_valid = 0;
    return 0;
  }

  moonbit_offscreen_target* target = moonbit_find_offscreen_target(image_id);
  if (target == NULL || !target->used) {
    g_readback_valid = 0;
    return 0;
  }

  moonbit_ensure_offscreen_gpu_texture(g_device, target);
  if (target->texture == NULL) {
    g_readback_valid = 0;
    return 0;
  }

  WGPUQueue queue = wgpuDeviceGetQueue(g_device);
  if (queue == NULL) {
    g_readback_valid = 0;
    return 0;
  }

  int32_t ok = moonbit_readback_copy_texture_now(
    g_device,
    queue,
    target->texture,
    target->width,
    target->height
  );
  wgpuQueueRelease(queue);
  return ok;
}

// ---------------------------------------------------------------------------
// Font file I/O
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
