# Công cụ khảo sát Runtime iOS 26.0.1 (iPhone 11 · Dopamine 3.0 Rootless)

Trước khi tinh chỉnh hook sâu cho iOS 26.0.1 (do `EthanArbuckle/carplay-cast` viết cho iOS 14 và nhiều class private của `SpringBoard`, `FrontBoard`, `DashBoard.framework` đã đổi tên hoặc chữ ký phương thức), bộ công cụ này giúp bạn lấy **danh sách class, selector, ivar và C symbol chính xác 100%** từ chính máy iPhone 11 iOS 26.0.1 của bạn.

## Cách 1 (Khuyên dùng — Nhanh & An toàn nhất): Cài `CarPlayProbe.deb`

`tools/probe_tweak/` là một tweak **chỉ đọc (read-only)**:
- **Không** hook thay đổi hành vi hệ thống (không gây Safe Mode / respring loop).
- Tự động chạy sau khi `SpringBoard` hoặc `CarPlayApp` khởi động 3 giây.
- Quét toàn bộ các class mục tiêu (`SBSceneManagerCoordinator`, `SBMainDisplaySceneManager`, `SBApplicationController`, `FBSceneManager`, `FBScene`, `UIRootSceneWindow`, `UIScenePresentationManager`, `SBSuspendedUnderLockManager`, `DBDashboard*`, `CAR*`, `AVExternalDevice`, `FBDisplayManager`, v.v.) và kiểm tra `dlsym("BKSDisplayServicesSetScreenBlanked")`.
- Ghi báo cáo ra:
  - `/var/jb/tmp/carplaysplit_probe_SpringBoard.txt`
  - `/var/jb/tmp/carplaysplit_probe_CarPlayApp.txt` (xuất hiện khi bạn cắm/kết nối CarPlay hoặc chạy CarPlay Simulator)

### Cài và lấy báo cáo:
1. Tải file `com.carplaysplit.probe_*_iphoneos-arm64.deb` từ tab **GitHub Actions → Artifacts** (hoặc tự build bằng `cd tools/probe_tweak && make package FINALPACKAGE=1`).
2. Cài `.deb` qua **Sileo** hoặc **Filza** → Respring.
3. Cắm CarPlay (nếu muốn lấy thêm báo cáo của `CarPlayApp`).
4. SSH vào iPhone 11 và chạy:
   ```bash
   cat /var/jb/tmp/carplaysplit_probe_SpringBoard.txt
   cat /var/jb/tmp/carplaysplit_probe_CarPlayApp.txt
   ```
5. Gỡ `CarPlayProbe` khỏi Sileo sau khi đã lấy xong báo cáo.

---

## Cách 2: Script chẩn đoán trực tiếp qua SSH (`inspect_ios26_ssh.sh`)

Chạy trên iPhone 11 qua SSH để kiểm tra môi trường Dopamine 3.0, ElleKit, đường dẫn `/var/jb`, trạng thái tiến trình và đọc log real-time:

```bash
scp tools/inspect_ios26_ssh.sh mobile@<IP_IPHONE>:/var/jb/tmp/
ssh mobile@<IP_IPHONE> "bash /var/jb/tmp/inspect_ios26_ssh.sh"
```

---

## Cách 3: Dump tĩnh từ IPSW iOS 26.0.1 (`dump_ipsw_headers.sh`)

Nếu bạn có máy Mac/Linux và muốn trích xuất header hoàn chỉnh của `SpringBoard`, `FrontBoard`, `DashBoard.framework`, `CarPlayServices.framework` mà không cần đụng tới máy:

```bash
chmod +x tools/dump_ipsw_headers.sh
./tools/dump_ipsw_headers.sh /path/to/iPhone12,1_26.0.1_*.ipsw ./ios26_headers
```

Yêu cầu cài [`ipsw`](https://github.com/blacktop/ipsw) (`brew install blacktop/tap/ipsw`).

---

## Cách 4: Khảo sát trực tiếp bằng Frida (`frida_carplay_inspect.js`)

Nếu bạn đã cài `frida-server` (rootless) trên iPhone 11:

```bash
# Khảo sát SpringBoard
frida -U SpringBoard -l tools/frida_carplay_inspect.js

# Khảo sát CarPlayApp (khi đang kết nối CarPlay)
frida -U CarPlay -l tools/frida_carplay_inspect.js
```
