# Zero-Link

เชื่อมคอม (Windows, Arch Linux) กับมือถือ (Android, iOS) ผ่าน LAN โดยตรง เข้ารหัสทั้งเส้นทาง ไม่ต้องมีบัญชี ไม่ผ่านเซิร์ฟเวอร์กลาง

สถานะ: **Beta** ตอนนี้จับคู่ด้วย QR เชื่อมต่อ และวัดเวลาไปกลับได้ ยังส่งภาพหน้าจอไม่ได้

## ติดตั้ง

โหลดจาก [Releases](https://github.com/9TheeXD/Zero-Link/releases)

| ระบบ | ไฟล์ | หมายเหตุ |
|---|---|---|
| Windows 10/11 | `*-windows-x64-setup.exe` | ตั้ง firewall ให้เฉพาะเครือข่าย Private |
| Windows แบบไม่ติดตั้ง | `*-windows-x64-portable.zip` | แตก zip แล้วเปิด `zero_link.exe` กดอนุญาต firewall เอง |
| Arch Linux | `*.pkg.tar.zst` | `sudo pacman -U <ไฟล์>` |
| Linux อื่น | `*-linux-x64.tar.gz` | ต้องมี GTK 3 |
| Android 7+ (arm64) | `*.apk` | ต้องอนุญาตให้ติดตั้งแอปนอก Store |
| iOS | `*-ios-unsigned.ipa` | เซ็นเองผ่าน SideStore, AltStore หรือ Sideloadly |

ไฟล์ Windows ไม่มีลายเซ็น SmartScreen จึงเตือนตอนเปิด ตรวจไฟล์ได้กับ `SHA256SUMS.txt`

## ใช้งาน

1. เปิดแอปบนคอม จะเห็น QR
2. ต่อมือถือกับ LAN เดียวกัน เปิดแอป แล้วสแกน
3. ครั้งต่อไปเปิดแอปแล้วต่อเอง

ถ้าต่อไม่ได้บน Windows ให้เช็กว่าเครือข่ายตั้งเป็น Private

## กุญแจเซ็น APK

Android ลงทับรุ่นเก่าได้เมื่อเซ็นด้วยกุญแจเดิมเท่านั้น สร้างครั้งเดียวใน WSL หรือ Linux แล้ว**เก็บ `zerolink.p12` กับรหัสผ่านสำรองไว้**

```bash
openssl req -x509 -newkey rsa:4096 -sha256 -days 10000 -subj "/CN=Zero-Link" -keyout key.pem -out cert.pem
openssl pkcs12 -export -name zerolink -inkey key.pem -in cert.pem -out zerolink.p12
base64 -w0 zerolink.p12
```

ใส่ใน GitHub ที่ Settings → Secrets and variables → Actions: `ANDROID_KEYSTORE_B64` คือผลจากคำสั่งสุดท้าย และ `ANDROID_KEYSTORE_PASSWORD` คือรหัสผ่านของ `.p12` ห้าม commit ไฟล์พวกนี้

## พัฒนา

ต้องมี Rust stable และ Flutter 3.50.4 โครงสร้าง กฎเลขเวอร์ชัน และข้อตกลงของโปรโตคอลอยู่ใน [CLAUDE.md](CLAUDE.md)

```bash
cargo test --workspace
```

```bash
cd apps/zero_link && flutter run
```
