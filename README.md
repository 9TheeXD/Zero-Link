# Zero Link

เชื่อมเครื่องไหนกับเครื่องไหนก็ได้ (Windows, Arch Linux, Android, iOS) ผ่าน LAN โดยตรง เข้ารหัสทั้งเส้นทาง ไม่ต้องมีบัญชี ไม่ผ่านเซิร์ฟเวอร์กลาง

เว็บ: https://zerolink.yumistack.net/

สถานะ: **Beta** ทุกเครื่องจับคู่กัน ดูและคุมจอเครื่องอื่น ใช้ SSH และ SFTP ได้ Windows, Linux (Wayland) และ Android ให้เครื่องอื่นดูและคุมได้ iPhone กับ iPad ให้ดูจอได้ และคุมผ่านบลูทูธได้ ใช้เครื่องอื่นเป็นจอเสริมของ Windows ได้หลายเครื่องพร้อมกัน

## ติดตั้ง

โหลดจาก [Releases](https://github.com/9TheeXD/Zero-Link/releases)

| ระบบ | ไฟล์ | หมายเหตุ |
|---|---|---|
| Windows 10/11 | `ZeroLink-…-Windows.exe` | เปิด firewall ให้เฉพาะแอปนี้ เฉพาะเครื่องใน LAN เดียวกัน |
| Windows แบบไม่ติดตั้ง | `ZeroLink-…-Windows-Portable.zip` | แตก zip แล้วเปิด `zero_link.exe` กดอนุญาต firewall ในแอป |
| Arch Linux | `ZeroLink-…-Arch.pkg.tar.zst` | `sudo pacman -U <ไฟล์>` |
| Linux อื่น | `ZeroLink-…-Linux-x86_64.AppImage` | Ubuntu 24.04, Debian 13, Fedora 40 ขึ้นไป (ต้องมี GTK 3 และ glibc 2.39) `chmod +x <ไฟล์>` แล้วเปิดได้เลย จะให้เครื่องอื่นคุมต้อง[เปิดสิทธิ์ก่อน](#ให้เครื่องอื่นคุม-linux) |
| Linux แบบไฟล์รวม | `ZeroLink-…-Linux.tar.gz` | ต้องมี GTK 3 และ GStreamer 1.22 ขึ้นไป (base, bad, ปลั๊กอิน PipeWire และ PulseAudio) ถ้าจะแชร์หน้าจอต้องใช้ Wayland |
| Android 7+ (arm64) | `ZeroLink-…-Android.apk` | ต้องอนุญาตให้ติดตั้งแอปนอก Store ให้เครื่องอื่นดูจอได้ แต่คุมไม่ได้ |
| Android แบบให้เครื่องอื่นคุมได้ | `ZeroLink-…-Android-Control.apk` | Google บล็อกถ้าเปิดไฟล์บนมือถือ ให้ลงจากคอมผ่านสาย USB: `adb install -r <ไฟล์>` |
| iOS | `ZeroLink-…-iOS.ipa` | เซ็นเองผ่าน SideStore, AltStore หรือ Sideloadly Apple ID แบบฟรีลงได้พร้อมกันแค่ 3 แอป นับตัว SideStore หรือ AltStore ด้วย ถ้าโปรแกรมถามเรื่อง App Extensions ให้เลือก **Keep App Extensions** ไม่อย่างนั้นแชร์จอไม่ได้ |

จอเสริมบน Windows ใช้ [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) (MIT) เพิ่มและปิดได้ในหน้าตั้งค่าของแอป ครั้งละหนึ่งจอ สูงสุด 16 จอ แต่ละจอดูได้ครั้งละหนึ่งเครื่อง

จอเสริมบน Linux ไม่ต้องลงไดรเวอร์ ให้เครื่องที่ดูจอกดเพิ่มเอง ใช้ได้บน KDE Plasma 6, GNOME, Sway และ Hyprland จอจะหายไปเองเมื่อเลิกดู บน Sway และ Hyprland เจ้าของคอมต้องกดยอมให้แชร์จอนั้นก่อน ส่วน KDE ที่เก่ากว่า Plasma 6.8 ใช้ได้กับแพ็กเกจ Arch เท่านั้น

ใน **การตั้งค่า > ตรวจเครื่องนี้** แอปจะบอกว่าระบบยังขาดอะไร พร้อมปุ่มแก้หรือเปิดหน้าที่ต้องไปตั้งค่า

### ส่วนที่ต้องลงเอง

ฟีเจอร์เหล่านี้มีในแอปแล้ว แต่ต้องใช้ของที่ไม่ได้แถมมา

| ระบบ | ใช้ทำอะไร | ต้องลง |
|---|---|---|
| Linux | แชร์หน้าจอ | `xdg-desktop-portal` กับตัวที่ตรงกับเดสก์ท็อป (`-kde`, `-gnome`, `-hyprland`, `-wlr`) และ `gst-plugin-pipewire` |
| Linux | ดูและแชร์วิดีโอ (AppImage มีให้แล้ว) | ปลั๊กอิน H.264 ของ GStreamer เช่น `gst-plugins-bad`, `gst-plugin-va`, `gst-libav` |
| Windows | ดูจอเครื่องอื่นด้วย HEVC (ถ้าไม่มี แอปใช้ H.264 แทน) | [HEVC Video Extensions](https://apps.microsoft.com/detail/9NMZLZ57R3T7) จาก Microsoft Store และการ์ดจอที่รองรับ |
| Linux | เก็บรหัสผ่าน SSH | `gnome-keyring` หรือ `kwallet` |
| Windows | ให้จอยเกมของเครื่องอื่นใช้กับเกมบนคอมนี้ | [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases/latest) (BSD-3-Clause) ผู้พัฒนาเลิกดูแลแล้วแต่ยังใช้งานได้ |
| Linux | อยู่ใน tray เมื่อปิดหน้าต่าง | `libayatana-appindicator` |
| Linux | ให้เครื่องอื่นปรับเสียง | `pactl` (แพ็กเกจ `libpulse` บน Arch) |
| Linux | คุม iPhone หรือ iPad | [BlueZ](https://www.bluez.org/) (แพ็กเกจ `bluez`) แล้วเปิดด้วย `sudo systemctl enable --now bluetooth` |

Windows และ Android อัปเดตจากในแอปได้เลย ระบบอื่นแอปจะพาไปหน้าโหลด

ไฟล์ Windows ยังไม่มีลายเซ็น SmartScreen จึงเตือนตอนเปิด ตรวจไฟล์ได้กับ `SHA256SUMS.txt` อ่าน[นโยบายการเซ็นโปรแกรม (Code signing policy)](https://zerolink.yumistack.net/privacy/#signing) และ[นโยบายความเป็นส่วนตัว](https://zerolink.yumistack.net/privacy/)

## ใช้งาน

1. เปิดแอปทั้งสองเครื่องใน LAN เดียวกัน
2. ที่เครื่องหนึ่ง เลือกอีกเครื่องจากรายการใกล้เคียง แล้วพิมพ์รหัส 6 หลักที่ขึ้นบนเครื่องนั้น หรือสแกน QR ถ้ามีกล้อง
3. ครั้งต่อไปเปิดแอปแล้วต่อเอง

ถ้าไม่เห็นกันในรายการ ให้พิมพ์ `IP:พอร์ต` ที่ขึ้นบนอีกเครื่อง พอร์ตเปลี่ยนเองได้เมื่อโปรแกรมอื่นใช้อยู่

### ดูและคุม Android

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู Android จะถามอีกครั้ง ต้องเปิด Zero Link ค้างหน้าจอไว้ตอนนั้น
- คุมเครื่อง: ใช้ไฟล์ `Android-Control` แล้วเปิดสิทธิ์การช่วยเหลือพิเศษให้ Zero Link แอปจะบอกทีละขั้น Android 13 ขึ้นไปต้องกด "อนุญาตการตั้งค่าที่จำกัด" ในหน้าข้อมูลแอปก่อน

### ดูและคุม iPhone กับ iPad

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู iOS จะถามอีกครั้ง ต้องเปิด Zero Link ค้างไว้ตอนนั้น
- คุมเครื่อง: iOS ไม่ให้แอปแตะหรือพิมพ์แทน เครื่องที่ดูอยู่จึงทำหน้าที่เป็นอุปกรณ์บลูทูธ ใช้ได้จาก Windows, Linux และ Android ที่มีบลูทูธและอยู่ใกล้กัน จับคู่ในการตั้งค่าบลูทูธของ iPhone แล้วเปิด การช่วยการเข้าถึง > ซูม หรือ AssistiveTouch แอปจะบอกทีละขั้น บางเครื่องไม่รองรับ แอปจะบอกถ้าใช้ไม่ได้

เมื่อมีเครื่องอื่นดูหรือคุมจอนี้อยู่ แอปจะบอกชื่อทุกเครื่องและมีปุ่มหยุดทันที บนคอมดูได้ที่ไอคอนใน tray ด้วย

### ปากกา หลายนิ้ว และจอยเกม

ตอนดูจอ Windows หรือ Linux ที่ให้คุมได้ ปากกาส่งน้ำหนักมือ ความเอียง และยางลบไปด้วย ในปุ่ม "เพิ่มเติม" เลือกส่งทุกนิ้ว (จอ Android ก็ได้ ตั้งแต่ Android 8) เปิดจอยบนหน้าจอมือถือ ปรับความเร็วตัวชี้ และหมุนเครื่องแทนก้านจอยได้ จอยเกมที่ต่อกับเครื่องที่ดูใช้ได้เลยและสั่นตามเกม บนคอมกดจับเมาส์ไว้เล่นเกมได้ (ฝั่ง Linux ต้องเป็น Wayland)

### ให้เครื่องอื่นคุม Linux

แพ็กเกจของ Arch ตั้งให้แล้ว ถ้าใช้ AppImage หรือ `.tar.gz` ให้รันครั้งเดียวแล้วล็อกอินใหม่

```bash
echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/70-zero-link-uinput.rules
echo uinput | sudo tee /etc/modules-load.d/zero-link.conf
```

### คุมคอมโดยไม่เปิดจอ

เปิดสิทธิ์ "เพลงและเสียง" หรือ "ระบบ" บนคอมก่อน (Windows และ Linux) แล้วเครื่องอื่นคุมเพลง ปรับเสียงแยกโปรแกรม ดูการทำงานของเครื่อง ล็อก พักเครื่อง รีสตาร์ต และปิดเครื่องได้

ปลุกคอมที่ปิดอยู่ได้จาก Windows, Linux และ Android ต้องเปิด Wake-on-LAN ใน BIOS และในการ์ดแลนก่อน และสองเครื่องต้องเคยต่อกันหลังเปิดสิทธิ์ "ระบบ" แล้ว iOS ปลุกไม่ได้เพราะ Apple ไม่ให้แอปทั่วไปส่งแบบกระจายทั้งวง

บน Linux การล็อกใช้โปรแกรมล็อกจอที่ฟัง logind เช่นของ KDE กับ GNOME หรือ hypridle

### พับแอปหรือปิดหน้าจอ

มือถือกับแท็บเล็ตที่ต่อกันแล้วจะต่อค้างไว้ และมีแจ้งเตือนแบบเงียบบอกว่าต่อกับเครื่องไหน ปิดได้ในหน้าตั้งค่าถ้าอยากประหยัดแบต ปัดแอปทิ้งคือเลิกต่อ

บน Windows และ Linux กด X แล้วแอปยังอยู่ใน tray ข้างนาฬิกา จะปิดจริงให้เลือก "ออก" จากเมนูของไอคอน ถ้าหน้าจอ Linux ที่ใช้ไม่มี tray (เช่น GNOME ที่ไม่ได้ลงส่วนเสริม) กด X คือปิดแอป

## พัฒนา

ต้องมี Rust stable และ Flutter 3.50.4 โครงสร้าง กฎเลขเวอร์ชัน และข้อตกลงของโปรโตคอลอยู่ใน [CLAUDE.md](CLAUDE.md)

```bash
cargo test --workspace
```

```bash
cd apps/zero_link && flutter run
```

## สัญญาอนุญาต

[MIT](LICENSE)
