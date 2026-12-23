// The only C in this renderer: GLFW's native window handles.
#include <stdint.h>
#if defined(_WIN32)
#define GLFW_EXPOSE_NATIVE_WIN32
#elif defined(__APPLE__)
#define GLFW_EXPOSE_NATIVE_COCOA
#include <objc/message.h>
#elif defined(__linux__)
#define GLFW_EXPOSE_NATIVE_X11
#endif
#include <GLFW/glfw3.h>
#include <GLFW/glfw3native.h>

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
