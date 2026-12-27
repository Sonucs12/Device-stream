#pragma once
// A small logo window shown while MyStream starts, closed when the first screen is drawn.
#include <windows.h>

namespace mystream {

class Splash {
 public:
  // Paints at once (the startup thread is busy loading, so it cannot wait for messages).
  static void Show() {
    if (window_ != nullptr) return;
    HINSTANCE instance = GetModuleHandle(nullptr);
    WNDCLASS cls = {};
    cls.lpfnWndProc = Proc;
    cls.hInstance = instance;
    cls.hCursor = LoadCursor(nullptr, IDC_ARROW);
    cls.lpszClassName = kClass;
    RegisterClass(&cls);
    const UINT dpi = GetDpiForSystem();
    const int size = static_cast<int>(320 * dpi / 96);
    const int x = (GetSystemMetrics(SM_CXSCREEN) - size) / 2;
    const int y = (GetSystemMetrics(SM_CYSCREEN) - size) / 2;
    window_ = CreateWindowEx(WS_EX_TOOLWINDOW, kClass, L"MyStream", WS_POPUP, x, y, size, size,
                             nullptr, nullptr, instance, nullptr);
    if (window_ == nullptr) return;
    ShowWindow(window_, SW_SHOWNOACTIVATE);
    UpdateWindow(window_);
  }

  static void Close() {
    if (window_ != nullptr) {
      DestroyWindow(window_);
      window_ = nullptr;
    }
  }

 private:
  static constexpr const wchar_t* kClass = L"MyStreamSplash";
  static inline HWND window_ = nullptr;

  static LRESULT CALLBACK Proc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
    if (message == WM_ERASEBKGND) return 1;
    if (message == WM_PAINT) {
      PAINTSTRUCT paint;
      HDC dc = BeginPaint(hwnd, &paint);
      RECT area;
      GetClientRect(hwnd, &area);
      HBRUSH brush = CreateSolidBrush(RGB(0x17, 0x13, 0x2B));
      FillRect(dc, &area, brush);
      DeleteObject(brush);
      const int icon = (area.right - area.left) * 45 / 100;
      // 101 is the app icon the Flutter runner embeds.
      HICON logo = static_cast<HICON>(LoadImage(GetModuleHandle(nullptr), MAKEINTRESOURCE(101),
                                                IMAGE_ICON, icon, icon, LR_DEFAULTCOLOR));
      if (logo != nullptr) {
        DrawIconEx(dc, (area.right - icon) / 2, (area.bottom - icon) / 2, logo, icon, icon, 0,
                   nullptr, DI_NORMAL);
        DestroyIcon(logo);
      }
      EndPaint(hwnd, &paint);
      return 0;
    }
    return DefWindowProc(hwnd, message, wparam, lparam);
  }
};

}  // namespace mystream
