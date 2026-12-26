#pragma once

#include <windows.h>
#include <commctrl.h>
#include <shellapi.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <memory>
#include <string>
#include <variant>

#pragma comment(lib, "Comctl32.lib")
#pragma comment(lib, "Shell32.lib")

namespace mystream {
using Value = flutter::EncodableValue;
using Channel = flutter::MethodChannel<Value>;

// Owned by the window subclass. Only the current balloon can navigate.
class Alerts {
 public:
  Alerts(HWND window, flutter::BinaryMessenger* messenger)
      : channel_(messenger, "devicestream/windows_alerts",
                 &flutter::StandardMethodCodec::GetInstance()) {
    icon_.cbSize = sizeof(icon_);
    icon_.hWnd = window;
    icon_.uCallbackMessage = WM_APP + 411;
    icon_.hIcon = reinterpret_cast<HICON>(GetClassLongPtrW(window, GCLP_HICON));
    if (!icon_.hIcon) icon_.hIcon = LoadIconW(nullptr, IDI_APPLICATION);
    wcscpy_s(icon_.szTip, L"MyStream");
    wcscpy_s(icon_.szInfoTitle, L"MyStream");
    icon_.dwInfoFlags = NIIF_INFO | NIIF_RESPECT_QUIET_TIME;
    channel_.SetMethodCallHandler([this](const auto& call, auto result) {
      if (IsIconic(icon_.hWnd) && call.arguments()) {
        const auto* message = std::get_if<std::string>(call.arguments());
        if (message) Show(call.method_name(), *message);
      }
      result->Success();
    });
  }

  static void Install(HWND window, flutter::BinaryMessenger* messenger) {
    auto alerts = std::make_unique<Alerts>(window, messenger);
    if (SetWindowSubclass(window, Handle, 411,
                          reinterpret_cast<DWORD_PTR>(alerts.get()))) {
      (void)alerts.release();
    }
  }

 private:
  Channel channel_;
  NOTIFYICONDATAW icon_{};
  bool visible_ = false;
  std::string destination_;

  void Clear() {
    if (visible_) Shell_NotifyIconW(NIM_DELETE, &icon_);
    visible_ = false;
  }

  void Show(const std::string& destination, const std::string& message) {
    if (message.empty()) return;
    // A connection status update must not bury a pending review prompt.
    if (visible_ && destination_ != "restore" && destination == "restore") return;
    const int count = MultiByteToWideChar(CP_UTF8, 0, message.c_str(), -1, nullptr, 0);
    if (count <= 1) return;
    std::wstring body(count, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, message.c_str(), -1, body.data(), count);
    Clear();
    destination_ = destination;
    ++icon_.uID;
    icon_.uFlags = NIF_ICON | NIF_TIP | NIF_MESSAGE;
    visible_ = Shell_NotifyIconW(NIM_ADD, &icon_) != FALSE;
    if (visible_) {
      wcsncpy_s(icon_.szInfo, body.c_str(), _TRUNCATE);
      icon_.uFlags = NIF_INFO;
      if (Shell_NotifyIconW(NIM_MODIFY, &icon_)) return;
      Clear();
    }
    FlashWindow(icon_.hWnd, TRUE);
  }

  static LRESULT CALLBACK Handle(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                 UINT_PTR id, DWORD_PTR data) {
    auto* self = reinterpret_cast<Alerts*>(data);
    if (msg == self->icon_.uCallbackMessage && wp == self->icon_.uID && self->visible_) {
      if (lp == NIN_BALLOONUSERCLICK || lp == WM_LBUTTONUP) {
        self->Clear();
        ShowWindow(hwnd, SW_RESTORE);
        SetForegroundWindow(hwnd);
        self->channel_.InvokeMethod(self->destination_, nullptr);
      } else if (lp == NIN_BALLOONTIMEOUT || lp == NIN_BALLOONHIDE) {
        self->Clear();
      }
      return 0;
    }
    if (msg == WM_SIZE && wp != SIZE_MINIMIZED) self->Clear();
    if (msg == WM_DESTROY) {
      RemoveWindowSubclass(hwnd, Handle, id);
      self->Clear();
      self->channel_.SetMethodCallHandler(nullptr);
      delete self;
    }
    return DefSubclassProc(hwnd, msg, wp, lp);
  }
};
}  // namespace mystream
