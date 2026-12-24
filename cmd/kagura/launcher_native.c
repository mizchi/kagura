#include <moonbit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <process.h>
#else
#include <unistd.h>
#endif

static char *c_string(moonbit_bytes_t bytes) {
  size_t length = Moonbit_array_length(bytes);
  char *text = malloc(length + 1);
  if (!text) { fputs("kagura: out of memory\n", stderr); exit(1); }
  memcpy(text, bytes, length);
  text[length] = 0;
  return text;
}

// Only the native process/UTF-8 ABI lives in C. No shell string is evaluated.
void kagura_launch_node(moonbit_bytes_t script, moonbit_bytes_t payload, moonbit_bytes_t assets) {
  char *source = c_string(script);
  char *data = c_string(payload);
  char *rest = c_string(assets);
  // Linux limits one argument to 128 KiB, so the assets are cut into several.
  const size_t piece = 100000;
  size_t length = strlen(rest);
  size_t pieces = (length + piece - 1) / piece;
  const char **args = calloc(8 + pieces, sizeof(char *));
  char *cut = malloc(length + pieces + 1);
  if (!args || !cut) { fputs("kagura: out of memory\n", stderr); exit(1); }
  const char *fixed[] = {"node", "--input-type=module", "-e", source, "--", data, __FILE__};
  memcpy(args, fixed, sizeof(fixed));
  char *at = cut;
  for (size_t i = 0; i < pieces; i++) {
    size_t size = length - i * piece < piece ? length - i * piece : piece;
    memcpy(at, rest + i * piece, size);
    at[size] = 0;
    args[7 + i] = at;
    at += size + 1;
  }
#ifdef _WIN32
  intptr_t status = _spawnvp(_P_WAIT, "node", args);
  if (status != -1) exit((int)status);
#else
  execvp("node", (char *const *)args);
#endif
  perror("kagura: unable to start Node.js 24+");
  free(source);
  free(data);
  free(rest);
  free(cut);
  free(args);
  exit(127);
}
