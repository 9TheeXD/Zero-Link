# สิ่งที่ต้องลงเอง

บางฟีเจอร์ต้องใช้ไดรเวอร์หรือโปรแกรมที่ Zero Link ไม่ได้แถมมา เพราะสัญญาอนุญาตของมัน หรือเพราะต้องเข้ากับระบบของคุณ ลงเฉพาะที่ต้องใช้ก็พอ

[[settings]] > [[checkNow]] แสดงว่าเครื่องนี้ขาดอะไร และเปิดหน้าที่ถูกต้องให้

## Windows

| ใช้ทำอะไร | ต้องลง |
|---|---|
| ดูแบบ HEVC ถ้าไม่มีแอปใช้ H.264 | [HEVC Video Extensions](https://apps.microsoft.com/detail/9NMZLZ57R3T7) จาก Microsoft Store และการ์ดจอที่รองรับ |
| จอยเกมของเครื่องอื่น | [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases/latest) ผู้พัฒนาเลิกดูแลแล้วแต่ยังใช้ได้ |
| ใช้มือถือเป็นไมค์ | [VB-CABLE](https://vb-audio.com/Cable/) ของ VB-Audio ฟรีสำหรับใช้ส่วนตัว ถ้าใช้ในงานดู[เงื่อนไข](https://vb-audio.com/Services/licensing.htm) |
| ต่อ iPhone หรือ iPad ด้วยสาย | [Apple Devices](https://apps.microsoft.com/detail/9np83lwlpz9k) หรือ iTunes ของ Apple |

## Linux

| ใช้ทำอะไร | ต้องลง |
|---|---|
| แชร์หน้าจอ | `xdg-desktop-portal` พร้อมตัวของหน้าจอที่ใช้ (`-kde`, `-gnome`, `-hyprland`, `-wlr`) และ `gst-plugin-pipewire` |
| ดูและแชร์วิดีโอ | ปลั๊กอิน H.264 ของ GStreamer เช่น `gst-plugins-bad`, `gst-plugin-va`, `gst-libav` ใน AppImage มีให้แล้ว |
| บันทึกรหัสผ่านและกุญแจ SSH | `gnome-keyring` หรือ `kwallet` |
| ใช้มือถือเป็นกล้องใน OBS หรือ Firefox | `gst-plugin-pipewire` และ `wireplumber` |
| ใช้มือถือเป็นกล้องใน Zoom, Discord, Chrome | [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback) บน Arch คือ `v4l2loopback-dkms` |
| อยู่ใน tray | `libayatana-appindicator` |
| ให้เครื่องอื่นปรับเสียง | `pactl` บน Arch อยู่ในแพ็กเกจ `libpulse` |
| คุม iPhone หรือ iPad | [BlueZ](https://www.bluez.org/) แล้วรัน `sudo systemctl enable --now bluetooth` |
| เปิดไฟล์และเว็บจาก Macro Deck | `xdg-utils` |

## Android

| ใช้ทำอะไร | ต้องลง |
|---|---|
| ให้เครื่องอื่นคุม และส่งคลิปบอร์ดทันทีจากทุกแอป | [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) ถ้าใช้ [Android-Control](install#the-full-version-android-control) ไม่ต้องมีเพื่อให้คุม |

## ทุกระบบ

| ใช้ทำอะไร | ต้องลง |
|---|---|
| ลิงก์จากนอกบ้านเมื่อเราเตอร์เปิดพอร์ตไม่ได้ | VPN เช่น [Tailscale](https://tailscale.com/download) หรือ [WireGuard](https://www.wireguard.com/install/) |
