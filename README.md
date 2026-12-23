# Zero Link

เชื่อมเครื่องไหนกับเครื่องไหนก็ได้ (Windows, Arch Linux, Android, iOS) ผ่าน LAN โดยตรง เข้ารหัสทั้งเส้นทาง ไม่ต้องมีบัญชี ไม่ผ่านเซิร์ฟเวอร์กลาง

เว็บ: https://9theexd.github.io/Zero-Link/

สถานะ: **Beta** ทุกเครื่องจับคู่กัน ดูและคุมจอเครื่องอื่น ใช้ SSH และ SFTP ได้ Windows, Linux (Wayland) และ Android ให้เครื่องอื่นดูและคุมได้ iOS ยังแชร์จอไม่ได้

## ติดตั้ง

โหลดจาก [Releases](https://github.com/9TheeXD/Zero-Link/releases)

| ระบบ | ไฟล์ | หมายเหตุ |
|---|---|---|
| Windows 10/11 | `ZeroLink-…-Windows.exe` | เปิด firewall ให้เฉพาะแอปนี้ เฉพาะเครื่องใน LAN เดียวกัน |
| Windows แบบไม่ติดตั้ง | `ZeroLink-…-Windows-Portable.zip` | แตก zip แล้วเปิด `zero_link.exe` กดอนุญาต firewall ในแอป |
| Arch Linux | `ZeroLink-…-Arch.pkg.tar.zst` | `sudo pacman -U <ไฟล์>` |
| Linux อื่น | `ZeroLink-…-Linux.tar.gz` | ต้องมี GTK 3 และ GStreamer 1.22 ขึ้นไป (base, bad, ปลั๊กอิน PipeWire) ถ้าจะแชร์หน้าจอต้องใช้ Wayland |
| Android 7+ (arm64) | `ZeroLink-…-Android.apk` | ต้องอนุญาตให้ติดตั้งแอปนอก Store |
| iOS | `ZeroLink-…-iOS.ipa` | เซ็นเองผ่าน SideStore, AltStore หรือ Sideloadly Apple ID แบบฟรีลงได้พร้อมกันแค่ 3 แอป นับตัว SideStore หรือ AltStore ด้วย |

Windows และ Android อัปเดตจากในแอปได้เลย ระบบอื่นแอปจะพาไปหน้าโหลด

ไฟล์ Windows ไม่มีลายเซ็น SmartScreen จึงเตือนตอนเปิด ตรวจไฟล์ได้กับ `SHA256SUMS.txt`

## ใช้งาน

1. เปิดแอปทั้งสองเครื่องใน LAN เดียวกัน
2. ที่เครื่องหนึ่ง เลือกอีกเครื่องจากรายการใกล้เคียง แล้วพิมพ์รหัส 6 หลักที่ขึ้นบนเครื่องนั้น หรือสแกน QR ถ้ามีกล้อง
3. ครั้งต่อไปเปิดแอปแล้วต่อเอง

ถ้าไม่เห็นกันในรายการ ให้พิมพ์ `IP:พอร์ต` ที่ขึ้นบนอีกเครื่อง พอร์ตเปลี่ยนเองได้เมื่อโปรแกรมอื่นใช้อยู่

### ดูและคุม Android

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู Android จะถามอีกครั้ง ต้องเปิด Zero Link ค้างหน้าจอไว้ตอนนั้น
- คุมเครื่อง: เปิดสิทธิ์การช่วยเหลือพิเศษให้ Zero Link แอปจะบอกทีละขั้น Android 13 ขึ้นไปต้องกด "อนุญาตการตั้งค่าที่จำกัด" ในหน้าข้อมูลแอปก่อน

### พับแอปหรือปิดหน้าจอ

มือถือกับแท็บเล็ตที่ต่อกันแล้วจะต่อค้างไว้ และมีแจ้งเตือนแบบเงียบบอกว่าต่อกับเครื่องไหน ปิดได้ในหน้าตั้งค่าถ้าอยากประหยัดแบต ปัดแอปทิ้งคือเลิกต่อ

## กุญแจเซ็น APK

Android ลงทับรุ่นเก่าได้เมื่อเซ็นด้วยกุญแจเดิมเท่านั้น สร้างครั้งเดียวใน WSL หรือ Linux แล้ว**เก็บ `zerolink.p12` กับรหัสผ่านสำรองไว้**

```bash
openssl req -x509 -newkey rsa:4096 -sha256 -days 10000 -subj "/CN=Zero Link" -keyout key.pem -out cert.pem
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
