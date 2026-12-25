/* The files of saves.mbt. Paths are UTF-8 and end with a zero. */
#include <errno.h>
#include <moonbit.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* A larger file is not a save, and a larger save is refused. */
#define LARGEST (16 * 1024 * 1024)

/* What kgr_save_lock returns in place of a lock. */
#define LOCK_BUSY (-1)
#define LOCK_ABSENT (-2)
/* A copy of a game holds the lock for a moment. After this long it is stuck. The
   time is measured, since a system may stretch a short rest several times. */
#define LOCK_PATIENCE_MS 1000
#define LOCK_REST_MS 5

/* In clock_native.c. */
double kagura_runtime_now_ms(void);

enum { LOCK_TAKEN, LOCK_HELD_ELSEWHERE, LOCK_UNSUPPORTED };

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

static int64_t open_lock(const char *path, int writing) {
  wchar_t *name = wide(path);
  HANDLE file = name ? CreateFileW(name, GENERIC_READ | GENERIC_WRITE,
                                   FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
                                   writing ? OPEN_ALWAYS : OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL)
                     : INVALID_HANDLE_VALUE;
  free(name);
  return file == INVALID_HANDLE_VALUE ? LOCK_ABSENT : (int64_t)(intptr_t)file;
}

static int try_lock(int64_t lock) {
  OVERLAPPED start = {0};
  if (LockFileEx((HANDLE)(intptr_t)lock, LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY, 0, 1, 0, &start)) {
    return LOCK_TAKEN;
  }
  DWORD error = GetLastError();
  return error == ERROR_LOCK_VIOLATION || error == ERROR_IO_PENDING ? LOCK_HELD_ELSEWHERE : LOCK_UNSUPPORTED;
}

static void close_lock(int64_t lock) {
  OVERLAPPED start = {0};
  UnlockFileEx((HANDLE)(intptr_t)lock, 0, 1, 0, &start);
  CloseHandle((HANDLE)(intptr_t)lock);
}

static void rest(void) { Sleep(LOCK_REST_MS); }

static unsigned long process_id(void) { return GetCurrentProcessId(); }

static int is_separator(char c) { return c == '/' || c == '\\'; }

MOONBIT_FFI_EXPORT int kgr_system(void) { return 1; }

#else

#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static FILE *open_file(const char *path, int writing) { return fopen(path, writing ? "wb" : "rb"); }

static void make_directory(const char *path) { mkdir(path, 0700); }

static int move_file(const char *from, const char *to) { return rename(from, to) == 0; }

static void remove_file(const char *path) { unlink(path); }

static int64_t open_lock(const char *path, int writing) {
  int file = open(path, O_RDWR | O_CLOEXEC | (writing ? O_CREAT : 0), 0600);
  return file < 0 ? LOCK_ABSENT : file;
}

static int try_lock(int64_t lock) {
  if (flock((int)lock, LOCK_EX | LOCK_NB) == 0) return LOCK_TAKEN;
  return errno == EWOULDBLOCK || errno == EINTR ? LOCK_HELD_ELSEWHERE : LOCK_UNSUPPORTED;
}

static void close_lock(int64_t lock) { close((int)lock); }

static void rest(void) {
  struct timespec pause = {0, LOCK_REST_MS * 1000000L};
  nanosleep(&pause, NULL);
}

static unsigned long process_id(void) { return (unsigned long)getpid(); }

static int is_separator(char c) { return c == '/'; }

#ifdef __APPLE__
MOONBIT_FFI_EXPORT int kgr_system(void) { return 2; }
#else
MOONBIT_FFI_EXPORT int kgr_system(void) { return 0; }
#endif

#endif

MOONBIT_FFI_EXPORT moonbit_bytes_t kgr_save_read(const unsigned char *path, int32_t *readable) {
  FILE *file = open_file((const char *)path, 0);
  moonbit_bytes_t data = NULL;
  int absent = !file && (errno == ENOENT || errno == ENOTDIR);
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
  readable[0] = data || absent;
  if (!readable[0]) fprintf(stderr, "kagura: cannot read %s\n", (const char *)path);
  return data ? data : moonbit_make_bytes(0, 0);
}

static int refuse(const char *what) {
  fprintf(stderr, "kagura: cannot save %s\n", what);
  return 0;
}

MOONBIT_FFI_EXPORT void kgr_save_no_directory(void) {
  refuse("without a home directory; KAGURA_SAVE_DIR can name a place");
}

static void make_parents(const char *path) {
  char *part = malloc(strlen(path) + 1);
  if (!part) return;
  strcpy(part, path);
  for (char *end = part + 1; *end; end++) {
    if (!is_separator(*end)) continue;
    char separator = *end;
    *end = 0;
    make_directory(part);
    *end = separator;
  }
  free(part);
}

/* The system lets go of the lock when the copy that holds it stops. */
MOONBIT_FFI_EXPORT int64_t kgr_save_lock(const unsigned char *path, int writing) {
  if (writing) make_parents((const char *)path);
  int64_t lock = open_lock((const char *)path, writing);
  if (lock == LOCK_ABSENT) return lock;
  double start = kagura_runtime_now_ms();
  for (;;) {
    int state = try_lock(lock);
    if (state == LOCK_TAKEN) return lock;
    if (state == LOCK_UNSUPPORTED) {
      close_lock(lock);
      return LOCK_ABSENT;
    }
    if (kagura_runtime_now_ms() - start >= LOCK_PATIENCE_MS) break;
    rest();
  }
  close_lock(lock);
  if (writing) refuse("while another copy of a game holds the saves");
  return LOCK_BUSY;
}

MOONBIT_FFI_EXPORT void kgr_save_unlock(int64_t lock) { close_lock(lock); }

MOONBIT_FFI_EXPORT int kgr_save_replace(const unsigned char *path, const unsigned char *data, int length) {
  const char *target = (const char *)path;
  size_t room = strlen(target) + 32;
  char *draft = malloc(room);
  if (!draft) return refuse(target);
  /* The number keeps two copies of a game out of each other's draft. */
  snprintf(draft, room, "%s.%lu.tmp", target, process_id());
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
