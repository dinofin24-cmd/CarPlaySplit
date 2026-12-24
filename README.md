# CarPlaySplit (iOS 26.0.1 · iPhone 11 A13 · Dopamine 3.0 Rootless)

Bộ công cụ khảo sát runtime iOS 26.0.1 và khung mã nguồn **Theos Rootless (`arm64e`)** để hiện thực tweak **chia đôi màn hình Apple CarPlay** trên iPhone 11 (chip A13) chạy iOS 26.0.1 đã jailbreak **Dopamine 3.0 rootless**.

Lấy cảm hứng nghiên cứu từ [EthanArbuckle/carplay-cast](https://github.com/EthanArbuckle/carplay-cast) (iOS 14) và thiết kế lại toàn bộ cho kiến trúc FrontBoard / DashBoard / rootless hiện đại.

---

## Tính năng chính trong khung kiến trúc

- **2 chế độ chia đôi màn hình:**
  - **Hybrid Mode (Khuyên dùng khi lái xe):** Giữ nguyên app CarPlay gốc ở nửa trái (pass-through cảm ứng + tự co safe area của `DashBoard`) kết hợp mở bất kỳ app iPhone nào ở nửa phải.
  - **Dual Split Mode:** Chạy song song 2 app iPhone (`Trái` + `Phải`) với thanh kéo chia tỷ lệ mượt (tự hít ở `35% / 50% / 60% / 70%`, chạm đúp để đổi bên).
- **Resize Scene thật (`UIScenePresenter` + `FBSMutableSceneSettings.frame`):** Thay vì scale thô khung hình iPhone bằng `CGAffineTransform`, mỗi pane cập nhật trực tiếp kích thước logic của `FBScene` giúp chữ rõ nét hơn; vẫn có nút chuyển sang **Aspect Scale Mode** cho các app khóa layout cứng.
- **Pass-through Floating Pill & App Picker ngay trên CarPlay:** Không cần hack icon grid phức tạp của `CarPlayApp` ở giai đoạn MVP; mọi thao tác chọn app, xoay dọc/ngang, phóng to/nhỏ, đóng/đổi bên thực hiện ngay trên thanh điều khiển gọn nhẹ.
- **Multi-App Keep-Alive & Audio Mixing:**
  - Giữ **cả 2 app** chạy foreground khi khóa màn hình iPhone 11 (`SBSuspendedUnderLockManager`, `FBScene`, safe `dlsym` `BKSDisplayServicesSetScreenBlanked`).
  - Hỗ trợ `AVAudioSessionCategoryOptionMixWithOthers` để bản đồ dẫn đường + YouTube/Spotify không tự tắt tiếng lẫn nhau.
- **Chế độ Debug ngay trên màn hình iPhone (`debugOnMainScreen`):** Test toàn bộ giao diện chia đôi mà không cần ngồi trong ô tô.

---

## Cấu trúc dự án

```text
CarPlaySplit/
├── Makefile / control / CarPlaySplit.plist   # Build Theos rootless (arm64e, ElleKit)
├── src/
│   ├── CPSCommon.h                           # Macro rootless, os_log, safe dynamic objc_msgSend
│   ├── CPSPreferences.h / .mm                # Cài đặt & trạng thái chia sẻ (/var/jb/...)
│   ├── CPSDisplayHelper.h / .mm              # Tìm CADisplay & FBSDisplayConfiguration của CarPlay
│   ├── CPSSceneHost.h / .mm                  # Host FBScene qua UIScenePresenter & resize frame
│   ├── CPSPaneController.h / .mm             # Quản lý từng cửa sổ (Trái/Phải) + thanh header gọn
│   ├── CPSAppPickerView.h / .mm              # Màn hình chọn app ngay trên CarPlay
│   ├── CPSSplitRootWindow.h / .mm            # UIRootSceneWindow + hitTest pass-through + Divider
│   ├── CPSSplitManager.h / .mm               # Điều phối 2 pane, kết nối/ngắt CarPlay
│   └── hooks/
│       ├── SpringBoard.xm                    # Hook SpringBoard (lifecycle, keep-alive, placeholder)
│       ├── CarPlayApp.xm                     # Hook động DashBoard.framework cho chế độ Hybrid
│       └── AppRuntime.xm                     # Hook nhẹ trong User App (orientation + Audio Mix)
├── tools/                                    # === VIỆC 1: Bộ công cụ khảo sát Runtime iOS 26.0.1 ===
│   ├── README.md                             # Hướng dẫn chạy khảo sát chi tiết
│   ├── inspect_ios26_ssh.sh                  # Script chẩn đoán môi trường qua SSH
│   ├── dump_ipsw_headers.sh                  # Script dump ObjC headers từ IPSW iOS 26.0.1
│   ├── frida_carplay_inspect.js              # Script Frida khảo sát live SpringBoard / CarPlayApp
│   └── probe_tweak/                          # Tweak chỉ đọc (CarPlayProbe.deb) xuất báo cáo runtime
└── .github/workflows/build-rootless.yml      # GitHub Actions tự động biên dịch cả 2 file .deb
```

---

## Quy trình triển khai từng bước trên iPhone 11 (iOS 26.0.1)

### Bước 1: Tải `.deb` build sẵn từ GitHub Actions (hoặc tự build bằng Theos trên macOS)
Mỗi lần push lên GitHub, workflow **Build Rootless Tweaks (arm64e)** trên macOS (Xcode new arm64e ABI) sẽ tự động biên dịch và xuất 2 file `.deb` trong mục **Actions → Artifacts**:
1. `com.carplaysplit.probe_*_iphoneos-arm64.deb` — Tweak thăm dò runtime an toàn (chỉ đọc).
2. `com.carplaysplit.tweak_*_iphoneos-arm64.deb` — Khung tweak chia đôi màn hình CarPlaySplit.

Nếu tự build trên máy Mac đã cài Theos:
```bash
# Build CarPlayProbe
cd tools/probe_tweak && make clean package FINALPACKAGE=1

# Build CarPlaySplit
cd ../.. && make clean package FINALPACKAGE=1
```

### Bước 2: Chạy khảo sát Runtime iOS 26.0.1 trên iPhone 11
Xem hướng dẫn đầy đủ trong [`tools/README.md`](tools/README.md):
1. Cài `CarPlayProbe` qua Sileo → Respring → Cắm CarPlay (nếu muốn lấy thêm class của `CarPlayApp`).
2. Lấy báo cáo từ máy qua SSH:
   ```bash
   cat /var/jb/tmp/carplaysplit_probe_SpringBoard.txt
   cat /var/jb/tmp/carplaysplit_probe_CarPlayApp.txt
   ```
3. Kiểm tra các selector thực tế của `FBScene`, `SBMainDisplaySceneManager`, `SBSuspendedUnderLockManager`, `DBDashboardRootViewController`, `BKSDisplayServicesSetScreenBlanked` và cập nhật nếu Apple đổi chữ ký trên bản build 26.0.1.

### Bước 3: Test thử CarPlaySplit ngay trên màn hình iPhone 11 (không cần ra xe)
1. Cài `CarPlaySplit` qua Sileo → Respring.
2. Bật chế độ **Debug Overlay** qua SSH trên iPhone 11:
   ```bash
   notifyutil -p com.carplaysplit.debug.toggle
   ```
   (Chạy lại lệnh trên lần nữa để tắt Debug Overlay.)
3. Xem log thời gian thực để kiểm tra quá trình launch/resize scene:
   ```bash
   log stream --style compact --predicate 'subsystem == "com.carplaysplit"'
   ```

---

## Lưu ý an toàn & bản quyền

- **An toàn giao thông:** Không xem video khi đang điều khiển xe. Tính năng giải trí chỉ dành cho hành khách hoặc khi xe đã dừng đỗ an toàn.
- **Giấy phép:** Apache-2.0. Ghi nhận công trình nghiên cứu mã nguồn mở từ [EthanArbuckle/carplay-cast](https://github.com/EthanArbuckle/carplay-cast).
