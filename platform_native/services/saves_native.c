/* The files of saves.mbt. Paths are UTF-8 and end with a zero. */
#include <moonbit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* A larger file is not a save, and a larger save is refused. */
#define LARGEST (16 * 1024 * 1024)

#ifdef _WIN32

#include <windows.h>

static wchar_t *wide(const char *path) {
  int size = MultiByteToWideChar(CP_UTF8, 0, path, -1, NULL, 0);
  wchar_t *name = size > 0 ? malloc((size_t)size * sizeof(wchar_t)) : NULL;
  if (name) MultiByteToWideChar(CP_UTF8, 0, path, -1, name, size);
  return name;
}

static FILE *open_file(const char *path, int writing) {
  wchar_t *name = wide(path);
  FILE *file = name ? _wfopen(name, writing ? L"wb" : L"rb") : NULL;
  free(name);
  return file;
}

static void make_directory(const char *path) {
  wchar_t *name = wide(path);
  if (name) CreateDirectoryW(name, NULL);
  free(name);
}

static int move_file(const char *from, const char *to) {
  wchar_t *source = wide(from), *target = wide(to);
  int moved = source && target && MoveFileExW(source, target, MOVEFILE_REPLACE_EXISTING);
  free(source);
  free(target);
  return moved;
}

static void remove_file(const char *path) {
  wchar_t *name = wide(path);
  if (name) DeleteFileW(name);
  free(name);
}

static unsigned long process_id(void) { return GetCurrentProcessId(); }

static int is_separator(char c) { return c == '/' || c == '\\'; }

MOONBIT_FFI_EXPORT int kgr_system(void) { return 1; }

#else

#include <sys/stat.h>
#include <unistd.h>

static FILE *open_file(const char *path, int writing) { return fopen(path, writing ? "wb" : "rb"); }

static void make_directory(const char *path) { mkdir(path, 0700); }

static int move_file(const char *from, const char *to) { return rename(from, to) == 0; }

static void remove_file(const char *path) { unlink(path); }

static unsigned long process_id(void) { return (unsigned long)getpid(); }

static int is_separator(char c) { return c == '/'; }

#ifdef __APPLE__
MOONBIT_FFI_EXPORT int kgr_system(void) { return 2; }
#else
MOONBIT_FFI_EXPORT int kgr_system(void) { return 0; }
#endif

#endif

MOONBIT_FFI_EXPORT moonbit_bytes_t kgr_save_read(const unsigned char *path) {
  FILE *file = open_file((const char *)path, 0);
  moonbit_bytes_t data = NULL;
  if (file && fseek(file, 0, SEEK_END) == 0) {
    long size = ftell(file);
    if (size >= 0 && size <= LARGEST && fseek(file, 0, SEEK_SET) == 0) {
      data = moonbit_make_bytes((int32_t)size, 0);
      if (fread(data, 1, (size_t)size, file) != (size_t)size) {
        moonbit_decref(data);
        data = NULL;
      }
    }
  }
  if (file) fclose(file);
  return data ? data : moonbit_make_bytes(0, 0);
}

static int refuse(const char *what) {
  fprintf(stderr, "kagura: cannot save %s\n", what);
  return 0;
}

MOONBIT_FFI_EXPORT void kgr_save_no_directory(void) {
  refuse("without a home directory; KAGURA_SAVE_DIR can name a place");
}

MOONBIT_FFI_EXPORT int kgr_save_replace(const unsigned char *path, const unsigned char *data, int length) {
  const char *target = (const char *)path;
  size_t room = strlen(target) + 32;
  char *draft = malloc(room);
  if (!draft) return refuse(target);
  /* The number keeps two copies of a game out of each other's draft. */
  snprintf(draft, room, "%s.%lu.tmp", target, process_id());
  for (char *end = draft + 1; *end; end++) {
    if (!is_separator(*end)) continue;
    char separator = *end;
    *end = 0;
    make_directory(draft);
    *end = separator;
  }
  FILE *file = length <= LARGEST ? open_file(draft, 1) : NULL;
  int stored = 0;
  if (file) {
    size_t written = fwrite(data, 1, (size_t)length, file);
    stored = fclose(file) == 0 && written == (size_t)length && move_file(draft, target);
    if (!stored) remove_file(draft);
  }
  free(draft);
  return stored ? 1 : refuse(target);
}
