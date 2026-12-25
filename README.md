# Zero Link

เชื่อมเครื่องไหนกับเครื่องไหนก็ได้ (Windows, Arch Linux, Android, iOS) ผ่าน LAN หรือสาย USB โดยตรง และผ่านอินเทอร์เน็ตถ้าเปิดเอง เข้ารหัสทั้งเส้นทาง ไม่ต้องมีบัญชี ไม่ผ่านเซิร์ฟเวอร์กลาง

เว็บ: https://zerolink.yumistack.net/

สถานะ: **Beta** ทุกเครื่องจับคู่กัน ดูและคุมจอเครื่องอื่น ใช้ SSH และ SFTP ได้ Windows, Linux (Wayland) และ Android ให้เครื่องอื่นดูและคุมได้ iPhone กับ iPad ให้ดูจอได้ และคุมผ่านบลูทูธได้ ใช้เครื่องอื่นเป็นจอเสริมของ Windows ได้หลายเครื่องพร้อมกัน

## ติดตั้ง

บน Windows ติดตั้งด้วยคำสั่งเดียวได้เลย ไม่ต้องโหลดไฟล์เอง

```powershell
winget install zerolink
# หรือ
winget install --id 9TheeXD.ZeroLink -e
```

ระบบอื่น หรืออยากได้เป็นไฟล์ โหลดจาก [Releases](https://github.com/9TheeXD/Zero-Link/releases)

| ระบบ | ไฟล์ | หมายเหตุ |
|---|---|---|
| Windows 10/11 | `ZeroLink-…-Windows.exe` | เปิด firewall ให้เฉพาะแอปนี้ เฉพาะเครื่องใน LAN เดียวกัน จนกว่าจะเปิด "ลิงก์จากนอกบ้าน" |
| Windows แบบไม่ติดตั้ง | `ZeroLink-…-Windows-Portable.zip` | แตก zip แล้วเปิด `zero_link.exe` กดอนุญาต firewall ในแอป |
| Arch Linux | `ZeroLink-…-Arch.pkg.tar.zst` | `sudo pacman -U <ไฟล์>` |
| Linux อื่น | `ZeroLink-…-Linux-x86_64.AppImage` | Ubuntu 24.04, Debian 13, Fedora 40 ขึ้นไป (ต้องมี GTK 3 และ glibc 2.39) `chmod +x <ไฟล์>` แล้วเปิดได้เลย จะให้เครื่องอื่นคุมต้อง[เปิดสิทธิ์ก่อน](#ให้เครื่องอื่นคุม-linux) |
| Linux แบบไฟล์รวม | `ZeroLink-…-Linux.tar.gz` | ต้องมี GTK 3 และ GStreamer 1.22 ขึ้นไป (base, bad, ปลั๊กอิน PipeWire และ PulseAudio) ถ้าจะแชร์หน้าจอต้องใช้ Wayland |
| Android 7+ (arm64) | `ZeroLink-…-Android.apk` | ต้องอนุญาตให้ติดตั้งแอปนอก Store ให้เครื่องอื่นดูจอได้ และคุมได้ผ่านแอปฟรี [Shizuku](#ดูและคุม-android) |
| Android ตัวเต็ม | `ZeroLink-…-Android-Control.apk` | คุมได้โดยไม่ต้องใช้ Shizuku และส่งการแจ้งเตือนไปที่คอมได้ [ต้องลงจากคอมด้วย adb](#ลงไฟล์-android-control-ด้วย-adb) |
| iOS | `ZeroLink-…-iOS.ipa` | เซ็นเองผ่าน SideStore, AltStore หรือ Sideloadly Apple ID แบบฟรีลงได้พร้อมกันแค่ 3 แอป นับตัว SideStore หรือ AltStore ด้วย ถ้าโปรแกรมถามเรื่อง App Extensions ให้เลือก **Keep App Extensions** ไม่อย่างนั้นแชร์จอไม่ได้ |

จอเสริมบน Windows ใช้ [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) (MIT) เพิ่มและปิดได้ในหน้าตั้งค่าของแอป ครั้งละหนึ่งจอ สูงสุด 16 จอ แต่ละจอดูได้ครั้งละหนึ่งเครื่อง

จอเสริมบน Linux ไม่ต้องลงไดรเวอร์ ให้เครื่องที่ดูจอกดเพิ่มเอง ใช้ได้บน KDE Plasma 6, GNOME, Sway และ Hyprland จอจะหายไปเองเมื่อเลิกดู บน Sway และ Hyprland เจ้าของคอมต้องกดยอมให้แชร์จอนั้นก่อน ส่วน KDE ที่เก่ากว่า Plasma 6.8 ใช้ได้กับแพ็กเกจ Arch เท่านั้น

ปกติ Windows ไม่ให้แอปไหนกดคำถามขอสิทธิ์ผู้ดูแลระบบหรือใช้หน้าจอล็อก ถ้าต้องการทำจากอุปกรณ์อื่น เปิดสวิตช์ “คำถามผู้ดูแลระบบและหน้าจอลงชื่อเข้าใช้” ในหน้าตั้งค่าของ Windows เครื่องนั้น (ปิดอยู่ตั้งแต่แรก และต้องติดตั้งแอปไว้ใน Program Files) หลังเปิดเครื่องใหม่ต้องลงชื่อเข้าใช้ที่เครื่องก่อนหนึ่งครั้ง เพราะแอปเริ่มทำงานหลังจากนั้น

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
| Android | ให้เครื่องอื่นคุม (ไฟล์ `Android-Control` ไม่ต้องใช้) และส่งคลิปบอร์ดทันทีจากทุกแอป | [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) (Apache-2.0) |
| Windows | ใช้มือถือเป็นไมค์ | [VB-CABLE](https://vb-audio.com/Cable/) ไดรเวอร์ของ VB-Audio ใช้ส่วนตัวฟรี ใช้ในงานดู[เงื่อนไข](https://vb-audio.com/Services/licensing.htm) |
| Linux | ใช้มือถือเป็นกล้องในโปรแกรมที่ไม่รู้จักกล้องของ PipeWire เช่น Zoom, Discord, Chrome | [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback) (GPL-2.0) โมดูลของเคอร์เนล บน Arch คือ `v4l2loopback-dkms` |
| Linux | ใช้มือถือเป็นกล้องใน OBS, Firefox | `gst-plugin-pipewire` กับ `wireplumber` (AppImage มีตัวแรกให้แล้ว) |
| Linux | อยู่ใน tray เมื่อปิดหน้าต่าง | `libayatana-appindicator` |
| Windows | ต่อ iPhone หรือ iPad ด้วยสาย | แอป [Apple Devices](https://apps.microsoft.com/detail/9np83lwlpz9k) หรือ iTunes (ของ Apple) |
| ทุกระบบ | ลิงก์จากนอกบ้านเมื่อเราเตอร์เปิดพอร์ตไม่ได้ | VPN เช่น [Tailscale](https://tailscale.com/download) (BSD-3-Clause) หรือ [WireGuard](https://www.wireguard.com/install/) (GPL-2.0 และ MIT) |
| Linux | ให้เครื่องอื่นปรับเสียง | `pactl` (แพ็กเกจ `libpulse` บน Arch) |
| Linux | คุม iPhone หรือ iPad | [BlueZ](https://www.bluez.org/) (แพ็กเกจ `bluez`) แล้วเปิดด้วย `sudo systemctl enable --now bluetooth` |
| Linux | ให้เครื่องอื่นเปิดไฟล์และเว็บ | `xdg-utils` (MIT) |

Windows และ Android อัปเดตจากในแอปได้เลย ระบบอื่นแอปจะพาไปหน้าโหลด

ไฟล์ Windows ยังไม่มีลายเซ็น SmartScreen จึงเตือนตอนเปิด ตรวจไฟล์ได้กับ `SHA256SUMS.txt` อ่าน[นโยบายความเป็นส่วนตัว](PRIVACY.md)

## ใช้งาน

1. เปิดแอปทั้งสองเครื่องใน LAN เดียวกัน
2. ที่เครื่องหนึ่ง เลือกอีกเครื่องจากรายการใกล้เคียง แล้วพิมพ์รหัส 6 หลักที่ขึ้นบนเครื่องนั้น หรือสแกน QR ถ้ามีกล้อง
3. ครั้งต่อไปเปิดแอปแล้วต่อเอง

ถ้าไม่เห็นกันในรายการ ให้พิมพ์ `IP:พอร์ต` ที่ขึ้นบนอีกเครื่อง พอร์ตเปลี่ยนเองได้เมื่อโปรแกรมอื่นใช้อยู่

### ต่อด้วยสาย USB

เร็วและนิ่งกว่า Wi-Fi ใช้ได้ระหว่างคอมกับมือถือหรือแท็บเล็ต ทั้งสองเครื่องเห็นกันเองเหมือนอยู่ใน LAN เดียวกัน

- Android: เสียบสาย แล้วเปิด "การแชร์อินเทอร์เน็ตผ่าน USB" (USB tethering) ในการตั้งค่า
- iPhone, iPad: เปิดฮอตสปอตส่วนบุคคล เสียบสาย แล้วแตะ "เชื่อถือ"

ถ้ามีทั้งสายและ Wi-Fi แอปเลือกสาย ถ้าเชื่อมต่อผ่าน Wi-Fi อยู่แล้ว ให้ตัดแล้วเชื่อมต่อใหม่ คอมอาจใช้เน็ตของมือถือระหว่างนั้น

### ลิงก์จากนอกบ้าน

ปิดไว้ตั้งแต่แรก เปิดได้ใน **การตั้งค่า > ลิงก์จากนอกบ้าน** ของเครื่องที่อยากต่อเข้ามา แล้วลิงก์กันในบ้านหนึ่งครั้ง

- ใช้ได้เฉพาะเครื่องที่จับคู่ไว้แล้ว การจับคู่ทำได้แค่ใน LAN เครื่องอื่นที่เรียกเข้ามาไม่ได้คำตอบ
- แอปขอให้เราเตอร์เปิดพอร์ต (UPnP หรือ NAT-PMP) และปิดคืนเมื่อปิดสวิตช์หรือออกจากแอป ไม่มีเซิร์ฟเวอร์กลาง ไม่มีบัญชี
- ถ้าที่อยู่ของเน็ตบ้านเปลี่ยน ให้ลิงก์ในบ้านใหม่หนึ่งครั้ง
- ถ้าเน็ตบ้านไม่มีที่อยู่ของตัวเอง (CGNAT) ใช้วิธีนี้ไม่ได้ แอปจะบอกตรง ๆ ให้ลง VPN อย่าง Tailscale หรือ WireGuard บนทั้งสองเครื่อง แล้วลิงก์ในบ้านหนึ่งครั้ง จากนั้นใช้ได้เหมือนอยู่ใน LAN เดียวกัน

### ดูและคุม Android

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู Android จะถามอีกครั้ง ต้องเปิด Zero Link ค้างหน้าจอไว้ตอนนั้น
- คุมเครื่อง: ลงแอปฟรี [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) แล้วเริ่มด้วย "Start via Wireless debugging" ไม่ต้อง root และ Android 11 ขึ้นไปไม่ต้องใช้คอม แอปจะบอกทีละขั้น ต้องเริ่ม Shizuku ใหม่ทุกครั้งที่ปิดเปิดมือถือ พิมพ์ภาษาไทยแบบนี้จะผ่านคลิปบอร์ดของมือถือ ของที่คัดลอกค้างไว้จะหาย มือถือบางยี่ห้อ เช่น Xiaomi ต้องเปิด "USB debugging (Security settings)" ด้วย
- ส่งคลิปบอร์ดอัตโนมัติ: Android 10 ขึ้นไปส่งตอนเปิด Zero Link ถ้ามี Shizuku จะส่งทันทีจากทุกแอป ปุ่ม **ส่งคลิปบอร์ด** ใช้ส่งเองได้เสมอ
- ไม่อยากใช้ Shizuku หรืออยากส่งการแจ้งเตือนไปที่คอม: ใช้ไฟล์ `Android-Control` ด้านล่าง คนส่วนใหญ่ไม่ต้องใช้แล้ว

### ลงไฟล์ Android-Control ด้วย adb

ตัวเต็มใช้การช่วยเหลือพิเศษของ Android ซึ่ง Google บล็อกถ้าเปิดไฟล์บนมือถือ จึงต้องลงจากคอม

1. บนมือถือ เปิด การตั้งค่า > เกี่ยวกับโทรศัพท์ แตะ "หมายเลขบิลด์" 7 ครั้ง แล้วเปิด "การแก้ไขข้อบกพร่อง USB" ในตัวเลือกสำหรับนักพัฒนาซอฟต์แวร์
2. บนคอม ลง adb แล้วเปิดเทอร์มินัลใหม่: Windows `winget install Google.PlatformTools`, Arch `sudo pacman -S android-tools`, Ubuntu หรือ Debian `sudo apt install adb`
3. ต่อสาย USB พิมพ์ `adb devices` แล้วแตะ "อนุญาต" บนมือถือ
4. โหลดไฟล์จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วในโฟลเดอร์นั้นพิมพ์ `adb install -r ZeroLink-X.Y.Z-Android-Control.apk` (ใส่เลขรุ่นจริง)
5. เปิดแอป แล้วทำตามที่บอกเพื่อเปิดการช่วยเหลือพิเศษ Android 13 ขึ้นไปอาจต้องกด "อนุญาตการตั้งค่าที่จำกัด" ในหน้าข้อมูลแอปก่อน

ลงทับแอปปกติได้และเครื่องที่จับคู่ไว้ยังอยู่ ถ้า adb ขึ้นว่า `INSTALL_FAILED_UPDATE_INCOMPATIBLE` ให้ถอนแอปเดิมก่อน

<details><summary>In English</summary>

The full version uses Android's accessibility service. Google blocks such a file when it is opened on the phone, so install it from a computer. Most people do not need it: the usual app is controlled through Shizuku.

1. On the phone, open Settings > About phone and tap "Build number" 7 times. Then turn on "USB debugging" in Developer options.
2. On the computer, install adb and open a new terminal: Windows `winget install Google.PlatformTools`, Arch `sudo pacman -S android-tools`, Ubuntu or Debian `sudo apt install adb`
3. Connect the phone by USB, type `adb devices`, and tap "Allow" on the phone.
4. Download the file from [Releases](https://github.com/9TheeXD/Zero-Link/releases) and type in its folder `adb install -r ZeroLink-X.Y.Z-Android-Control.apk` (with the real version).
5. Open the app and follow what it says to turn on the accessibility service. Android 13 or newer may want "Allow restricted settings" in App info first.

It replaces the usual app and keeps its devices. If adb says `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, remove the app first.

</details>

### ดูและคุม iPhone กับ iPad

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู iOS จะถามอีกครั้ง ต้องเปิด Zero Link ค้างไว้ตอนนั้น
- คุมเครื่อง: iOS ไม่ให้แอปแตะหรือพิมพ์แทน เครื่องที่ดูอยู่จึงทำหน้าที่เป็นอุปกรณ์บลูทูธ ใช้ได้จาก Windows, Linux และ Android ที่มีบลูทูธและอยู่ใกล้กัน จับคู่ในการตั้งค่าบลูทูธของ iPhone แล้วเปิด การช่วยการเข้าถึง > ซูม หรือ AssistiveTouch แอปจะบอกทีละขั้น บางเครื่องไม่รองรับ แอปจะบอกถ้าใช้ไม่ได้

เมื่อมีเครื่องอื่นดูหรือคุมจอนี้อยู่ แอปจะบอกชื่อทุกเครื่องและมีปุ่มหยุดทันที บนคอมดูได้ที่ไอคอนใน tray ด้วย

### ซูมจอที่ดูอยู่

กางหรือบีบสองนิ้วบนจอหรือทัชแพดเพื่อซูมภาพ จอจริงของเครื่องนั้นไม่เปลี่ยน ใช้เมาส์ก็ซูมได้จากปุ่ม "เพิ่มเติม" หรือกด Ctrl+Alt+Shift พร้อมล้อเลื่อน ใน "ตัวชี้ ซูม และจอยเกม" เลือกได้ว่าให้ภาพเลื่อนตามเมื่อตัวชี้ถึงขอบ ให้ตัวชี้อยู่ตรงกลางตลอด หรือไม่ตาม

### ปากกา หลายนิ้ว และจอยเกม

ตอนดูจอ Windows หรือ Linux ที่ให้คุมได้ ปากกาส่งน้ำหนักมือ ความเอียง และยางลบไปด้วย ในปุ่ม "เพิ่มเติม" เลือกส่งทุกนิ้ว (จอ Android ก็ได้ ตั้งแต่ Android 8) เปิดจอยบนหน้าจอมือถือ ปรับความเร็วตัวชี้ และหมุนเครื่องแทนก้านจอยได้ จอยบนหน้าจอเลือกแบบ Xbox, PlayStation, Nintendo หรือย้อนยุคได้ และกด "จัดปุ่มจอย" เพื่อย้าย ปรับขนาด ซ่อน หรือเพิ่มปุ่มเอง เกมจะเห็นเป็นจอย Xbox ทุกแบบ ตำแหน่งปุ่มจึงตรงกัน แต่สัญลักษณ์ในเกมเป็นของ Xbox จอยเกมที่ต่อกับเครื่องที่ดูใช้ได้เลยและสั่นตามเกม บนคอมกดจับเมาส์ไว้เล่นเกมได้ (ฝั่ง Linux ต้องเป็น Wayland)

### ใช้มือถือเป็นกล้องและไมค์ของคอม

เปิดได้จากทั้งสองฝั่ง: บนมือถือเลือกคอมแล้วกด "เป็นกล้องและไมค์ให้…" หรือเปิดสิทธิ์ "กล้องและไมค์" ให้คอมนั้นก่อน แล้วกดใช้จากคอม จากนั้นเลือกกล้องและไมค์ชื่อ `Zero Link` ในโปรแกรมที่จะใช้ มือถือบอกตลอดว่าใครใช้อยู่และหยุดได้ทันที ใช้ได้ทีละคอม

- Windows: กล้องต้องใช้ Windows 11 และลงแอปด้วยตัวติดตั้ง ส่วนไมค์ต้องลง VB-CABLE แล้วเลือกไมค์ชื่อ `CABLE Output`
- Linux: OBS ใช้ได้เลย Firefox ของบางดิสโทรต้องเปิด `media.webrtc.camera.allow-pipewire` ใน `about:config` ส่วน Chrome เปิดที่ `chrome://flags/#enable-webrtc-pipewire-camera` หรือลง v4l2loopback แล้วใช้ได้ทุกโปรแกรม
- iOS: ต้องเปิด Zero Link ค้างหน้าจอไว้ บน iPad ต้องเปิดเต็มจอ ส่วน Android พับแอปได้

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

### การแจ้งเตือนของมือถือบนคอม

ใช้ไฟล์ `Android-Control` เปิดสิทธิ์ "การแจ้งเตือน" ให้เครื่องที่ต้องการ แล้วทำตามที่แอปบอก การแจ้งเตือนจะขึ้นบนคอม ปิดและตอบข้อความจากตรงนั้นได้ เลือกได้ว่าไม่ส่งของแอปไหน ถ้าเป็น Android 14 หรือเก่ากว่า แอป SMS จะปิดไว้ก่อนเพราะระบบไม่ซ่อนรหัส OTP การแจ้งเตือนของ iPhone ยังส่งไม่ได้

### Macro Deck (แผงปุ่มลัด)

กด "Macro Deck (แผงปุ่มลัด)" ในหน้าของคอมที่ต่ออยู่ แล้วแตะรูปดินสอเพื่อจัดปุ่มเอง ปุ่มหนึ่งกดคีย์บอร์ด พิมพ์ข้อความ คุมเพลงและเสียง ล็อกหรือปิดเครื่อง เปิดโปรแกรม ไฟล์ หรือเว็บ หรือทำหลายอย่างต่อกันได้ แต่ละอย่างใช้สิทธิ์ที่เปิดไว้บนคอมเครื่องนั้น การเปิดโปรแกรมต้องเปิดสิทธิ์ "เปิดเทอร์มินัล"

แผงเปลี่ยนหน้าเองตามโปรแกรมที่อยู่หน้าสุดได้ เมื่อเปิดสิทธิ์ "ระบบ" ใช้ได้บน Windows, KDE Plasma, Hyprland, Sway และ X11 ส่วน GNOME บน Wayland ไม่บอกแอปอื่นว่าโปรแกรมไหนอยู่หน้าสุด

ปุ่มที่ต้องมีเงื่อนไขหรือทำซ้ำ เขียนเป็นสคริปต์ [Rhai](https://rhai.rs/book/) ได้ ในหน้าแก้ไขมีคำสั่งทั้งหมดให้ดู สคริปต์ทำได้เท่าที่ปุ่มทำได้ และเปิดไฟล์หรือใช้เน็ตไม่ได้

### พับแอปหรือปิดหน้าจอ

มือถือกับแท็บเล็ตที่ต่อกันแล้วจะต่อค้างไว้ และมีแจ้งเตือนแบบเงียบบอกว่าต่อกับเครื่องไหน ปิดได้ในหน้าตั้งค่าถ้าอยากประหยัดแบต ปัดแอปทิ้งคือเลิกต่อ

ถ้า Android ปิดการเชื่อมต่อเองเมื่อพับแอปไว้นานๆ ไปที่ ตั้งค่า > ตรวจเครื่องนี้ > "ทำงานเบื้องหลังได้ต่อเนื่อง" แล้วตั้งแบตเตอรี่ของแอปเป็น "ไม่จำกัด"

บน Windows และ Linux กด X แล้วแอปยังอยู่ใน tray ข้างนาฬิกา จะปิดจริงให้เลือก "ออก" จากเมนูของไอคอน ถ้าหน้าจอ Linux ที่ใช้ไม่มี tray (เช่น GNOME ที่ไม่ได้ลงส่วนเสริม) กด X คือปิดแอป

## พัฒนา

วิธีลง Google Play อยู่ใน [packaging/android/play.md](packaging/android/play.md)

ต้องมี Rust stable และ Flutter 3.50.4 โครงสร้าง กฎเลขเวอร์ชัน และข้อตกลงของโปรโตคอลอยู่ใน [CLAUDE.md](CLAUDE.md)

```bash
cargo test --workspace
```

```bash
cd apps/zero_link && flutter run
```

## สัญญาอนุญาต

[MIT](LICENSE)
