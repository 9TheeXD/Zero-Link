<div align="center">

<img src="docs/img/icon-180.png" width="88" alt="">

# Zero Link

ดูจอ คุม และส่งไฟล์ระหว่างเครื่องไหนกับเครื่องไหนก็ได้<br>
Windows, Linux, Android, iPhone และ iPad

[![รุ่นล่าสุด](https://img.shields.io/github/v/release/9TheeXD/Zero-Link?include_prereleases&label=beta&color=00674f)](https://github.com/9TheeXD/Zero-Link/releases)
[![MIT](https://img.shields.io/badge/license-MIT-00674f)](LICENSE)

[เว็บไซต์](https://zerolink.yumistack.net/) &nbsp;|&nbsp; [ติดตั้ง](#ติดตั้ง) &nbsp;|&nbsp; [เริ่มใช้](#เริ่มใช้) &nbsp;|&nbsp; [วิธีใช้แต่ละอย่าง](#วิธีใช้แต่ละอย่าง) &nbsp;|&nbsp; [English](https://zerolink.yumistack.net/en/)

<img src="docs/img/screen.webp" width="820" alt="ดูและคุมจอคอมจากแท็บเล็ต มีแถบปุ่มคีย์บอร์ดอยู่ด้านล่าง">

</div>

เครื่องต่อหากันตรง ๆ ผ่าน LAN หรือสาย USB และผ่านอินเทอร์เน็ตถ้าเปิดเอง เข้ารหัสทั้งเส้นทาง ไม่ต้องมีบัญชี ไม่ผ่านเซิร์ฟเวอร์กลาง ตอนนี้ยังเป็นรุ่น Beta

| | |
|---|---|
| **จอ** | ดูและคุมจอเครื่องอื่น หรือใช้แท็บเล็ตเป็นจอเสริมของคอม ได้หลายเครื่องพร้อมกัน |
| **เทอร์มินัลและไฟล์** | SSH และ SFTP ไปเครื่องที่จับคู่ไว้หรือเซิร์ฟเวอร์ไหนก็ได้ ลากไฟล์ข้ามเครื่องได้ |
| **มือถือช่วยคอม** | เป็นกล้องและไมค์ เป็นจอยเกม หรือเป็น Macro Deck ที่จัดปุ่มเอง |
| **ใช้ต่อเนื่องกัน** | คลิปบอร์ด การแจ้งเตือน เพลงและเสียง เปิด ล็อก และปิดคอมจากอีกเครื่อง |

iPhone กับ iPad ให้เครื่องอื่นดูจอได้ ส่วนการคุมต้องผ่านบลูทูธ บน Linux ต้องใช้ Wayland ถ้าจะแชร์จอ

## ติดตั้ง

บน Windows ใช้คำสั่งเดียว

```powershell
winget install zerolink
```

ระบบอื่น กดที่ชื่อเพื่อดูขั้นตอน ไฟล์ทั้งหมดอยู่ใน [Releases](https://github.com/9TheeXD/Zero-Link/releases)

<details>
<summary><b>Windows 10 และ 11</b></summary>

ถ้าคำสั่งด้านบนหาไม่เจอ ใช้ชื่อเต็ม

```powershell
winget install --id 9TheeXD.ZeroLink -e
```

หรือโหลดไฟล์จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases)

- `ZeroLink-…-Windows.exe` ตัวติดตั้ง เปิด firewall ให้เฉพาะแอปนี้ เฉพาะเครื่องใน LAN เดียวกัน จนกว่าจะเปิด "ลิงก์จากนอกบ้าน"
- `ZeroLink-…-Windows-Portable.zip` ไม่ต้องติดตั้ง แตก zip แล้วเปิด `zero_link.exe` กดอนุญาต firewall ในแอป

ไฟล์ Windows ยังไม่มีลายเซ็น SmartScreen จึงเตือนตอนเปิด ให้กด "ข้อมูลเพิ่มเติม" แล้วกด "เรียกใช้ต่อไป" ตรวจไฟล์ได้กับ `SHA256SUMS.txt`

</details>

<details>
<summary><b>Android 7 ขึ้นไป</b></summary>

1. โหลด `ZeroLink-…-Android.apk` จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases) (เครื่องแบบ arm64)
2. แตะไฟล์ อนุญาตให้ติดตั้งแอปนอก Store แล้วกดติดตั้ง
3. ถ้าจะให้เครื่องอื่นคุมมือถือเครื่องนี้ แอปจะพาลงแอปฟรี [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) ทีละขั้น

<details>
<summary>ตัวเต็ม <code>Android-Control</code>: คุมได้โดยไม่ใช้ Shizuku และส่งการแจ้งเตือนไปที่คอม</summary>

ตัวเต็มใช้การช่วยเหลือพิเศษของ Android ซึ่ง Google บล็อกถ้าเปิดไฟล์บนมือถือ จึงต้องลงจากคอม

1. บนมือถือ เปิด การตั้งค่า > เกี่ยวกับโทรศัพท์ แตะ "หมายเลขบิลด์" 7 ครั้ง แล้วเปิด "การแก้ไขข้อบกพร่อง USB" ในตัวเลือกสำหรับนักพัฒนาซอฟต์แวร์
2. บนคอม ลง adb แล้วเปิดเทอร์มินัลใหม่: Windows `winget install Google.PlatformTools`, Arch `sudo pacman -S android-tools`, Ubuntu หรือ Debian `sudo apt install adb`
3. ต่อสาย USB พิมพ์ `adb devices` แล้วแตะ "อนุญาต" บนมือถือ
4. โหลดไฟล์จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วในโฟลเดอร์นั้นพิมพ์ `adb install -r ZeroLink-X.Y.Z-Android-Control.apk` (ใส่เลขรุ่นจริง)
5. เปิดแอป แล้วทำตามที่บอกเพื่อเปิดการช่วยเหลือพิเศษ Android 13 ขึ้นไปอาจต้องกด "อนุญาตการตั้งค่าที่จำกัด" ในหน้าข้อมูลแอปก่อน

ลงทับแอปปกติได้และเครื่องที่จับคู่ไว้ยังอยู่ ถ้า adb ขึ้นว่า `INSTALL_FAILED_UPDATE_INCOMPATIBLE` ให้ถอนแอปเดิมก่อน

</details>

<details>
<summary>Android-Control in English</summary>

The full version uses Android's accessibility service. Google blocks such a file when it is opened on the phone, so install it from a computer. Most people do not need it: the usual app is controlled through Shizuku.

1. On the phone, open Settings > About phone and tap "Build number" 7 times. Then turn on "USB debugging" in Developer options.
2. On the computer, install adb and open a new terminal: Windows `winget install Google.PlatformTools`, Arch `sudo pacman -S android-tools`, Ubuntu or Debian `sudo apt install adb`
3. Connect the phone by USB, type `adb devices`, and tap "Allow" on the phone.
4. Download the file from [Releases](https://github.com/9TheeXD/Zero-Link/releases) and type in its folder `adb install -r ZeroLink-X.Y.Z-Android-Control.apk` (with the real version).
5. Open the app and follow what it says to turn on the accessibility service. Android 13 or newer may want "Allow restricted settings" in App info first.

It replaces the usual app and keeps its devices. If adb says `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, remove the app first.

</details>

</details>

<details>
<summary><b>iPhone และ iPad</b></summary>

1. ลง [SideStore](https://sidestore.io), [AltStore](https://altstore.io) หรือ [Sideloadly](https://sideloadly.io)
2. โหลด `ZeroLink-…-iOS.ipa` จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วเปิดด้วยโปรแกรมนั้น
3. ถ้าถามเรื่อง App Extensions ให้เลือก **Keep App Extensions** ไม่อย่างนั้นแชร์จอไม่ได้

Apple ID แบบฟรีลงได้พร้อมกันแค่ 3 แอป นับตัว SideStore หรือ AltStore ด้วย และต้องต่ออายุทุก 7 วัน

</details>

<details>
<summary><b>Linux</b></summary>

<details>
<summary>Arch และดิสโทรที่ใช้ pacman</summary>

โหลด `ZeroLink-…-Arch.pkg.tar.zst` จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วในโฟลเดอร์นั้นพิมพ์

```bash
sudo pacman -U ZeroLink-*-Arch.pkg.tar.zst
```

</details>

<details>
<summary>ดิสโทรอื่น: Ubuntu, Debian, Fedora</summary>

AppImage ใช้ได้บน Ubuntu 24.04, Debian 13, Fedora 40 ขึ้นไป (ต้องมี GTK 3 และ glibc 2.39) โหลด `ZeroLink-…-Linux-x86_64.AppImage` จาก [Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วในโฟลเดอร์นั้นพิมพ์

```bash
chmod +x ZeroLink-*.AppImage
```

```bash
./ZeroLink-*.AppImage
```

หรือใช้ `ZeroLink-…-Linux.tar.gz` ซึ่งต้องมี GTK 3 และ GStreamer 1.22 ขึ้นไป (base, bad, ปลั๊กอิน PipeWire และ PulseAudio)

ถ้าจะให้เครื่องอื่นคุมคอมเครื่องนี้ ต้องเปิดสิทธิ์ก่อนหนึ่งครั้ง ดู "ให้เครื่องอื่นคุม Linux" ด้านล่าง

</details>

</details>

Windows และ Android อัปเดตจากในแอปได้เลย ระบบอื่นแอปจะพาไปหน้าโหลด

## เริ่มใช้

1. เปิดแอปทั้งสองเครื่องใน LAN เดียวกัน
2. ที่เครื่องหนึ่ง เลือกอีกเครื่องจากรายการใกล้เคียง แล้วพิมพ์รหัส 6 หลักที่ขึ้นบนเครื่องนั้น หรือสแกน QR ถ้ามีกล้อง
3. ที่เครื่องที่จะถูกดูหรือคุม เปิดสิทธิ์ให้อีกเครื่อง ทุกสิทธิ์ปิดไว้ตั้งแต่แรก

ครั้งต่อไปเปิดแอปแล้วต่อเอง ถ้าไม่เห็นกันในรายการ ให้พิมพ์ `IP:พอร์ต` ที่ขึ้นบนอีกเครื่อง พอร์ตเปลี่ยนเองได้เมื่อโปรแกรมอื่นใช้อยู่

เมื่อมีเครื่องอื่นดูหรือคุมจอนี้อยู่ แอปจะบอกชื่อทุกเครื่องและมีปุ่มหยุดทันที บนคอมดูได้ที่ไอคอนใน tray ด้วย

ถ้าอะไรใช้ไม่ได้ เปิด **การตั้งค่า > ตรวจเครื่องนี้** แอปจะบอกว่าระบบยังขาดอะไร พร้อมปุ่มแก้หรือเปิดหน้าที่ต้องไปตั้งค่า

<p align="center">
<img src="docs/img/files.webp" width="410" alt="หน้าไฟล์ มีไฟล์ของเครื่องนี้กับของเซิร์ฟเวอร์อยู่ข้างกัน">
<img src="docs/img/term-zero-link.webp" width="410" alt="เทอร์มินัลที่ต่ออยู่กับเซิร์ฟเวอร์">
</p>

## วิธีใช้แต่ละอย่าง

### เชื่อมต่อ

<details>
<summary><b>ต่อด้วยสาย USB</b></summary>

เร็วและนิ่งกว่า Wi-Fi ใช้ได้ระหว่างคอมกับมือถือหรือแท็บเล็ต ทั้งสองเครื่องเห็นกันเองเหมือนอยู่ใน LAN เดียวกัน

- Android: เสียบสาย แล้วเปิด "การแชร์อินเทอร์เน็ตผ่าน USB" (USB tethering) ในการตั้งค่า
- iPhone, iPad: เปิดฮอตสปอตส่วนบุคคล เสียบสาย แล้วแตะ "เชื่อถือ"

ถ้ามีทั้งสายและ Wi-Fi แอปเลือกสาย ถ้าเชื่อมต่อผ่าน Wi-Fi อยู่แล้ว ให้ตัดแล้วเชื่อมต่อใหม่ คอมอาจใช้เน็ตของมือถือระหว่างนั้น

</details>

<details>
<summary><b>ลิงก์จากนอกบ้าน</b></summary>

ปิดไว้ตั้งแต่แรก เปิดได้ใน **การตั้งค่า > ลิงก์จากนอกบ้าน** ของเครื่องที่อยากต่อเข้ามา แล้วลิงก์กันในบ้านหนึ่งครั้ง

- ใช้ได้เฉพาะเครื่องที่จับคู่ไว้แล้ว การจับคู่ทำได้แค่ใน LAN เครื่องอื่นที่เรียกเข้ามาไม่ได้คำตอบ
- แอปขอให้เราเตอร์เปิดพอร์ต (UPnP หรือ NAT-PMP) และปิดคืนเมื่อปิดสวิตช์หรือออกจากแอป ไม่มีเซิร์ฟเวอร์กลาง ไม่มีบัญชี
- ถ้าที่อยู่ของเน็ตบ้านเปลี่ยน ให้ลิงก์ในบ้านใหม่หนึ่งครั้ง
- ถ้าเน็ตบ้านไม่มีที่อยู่ของตัวเอง (CGNAT) ใช้วิธีนี้ไม่ได้ แอปจะบอกตรง ๆ ให้ลง VPN อย่าง Tailscale หรือ WireGuard บนทั้งสองเครื่อง แล้วลิงก์ในบ้านหนึ่งครั้ง จากนั้นใช้ได้เหมือนอยู่ใน LAN เดียวกัน

</details>

<details>
<summary><b>พับแอปหรือปิดหน้าจอ</b></summary>

มือถือกับแท็บเล็ตที่ต่อกันแล้วจะต่อค้างไว้ และมีแจ้งเตือนแบบเงียบบอกว่าต่อกับเครื่องไหน ปิดได้ในหน้าตั้งค่าถ้าอยากประหยัดแบต ปัดแอปทิ้งคือเลิกต่อ

ถ้า Android ปิดการเชื่อมต่อเองเมื่อพับแอปไว้นานๆ ไปที่ ตั้งค่า > ตรวจเครื่องนี้ > "ทำงานเบื้องหลังได้ต่อเนื่อง" แล้วตั้งแบตเตอรี่ของแอปเป็น "ไม่จำกัด"

บน Windows และ Linux กด X แล้วแอปยังอยู่ใน tray ข้างนาฬิกา จะปิดจริงให้เลือก "ออก" จากเมนูของไอคอน ถ้าหน้าจอ Linux ที่ใช้ไม่มี tray (เช่น GNOME ที่ไม่ได้ลงส่วนเสริม) กด X คือปิดแอป

</details>

### จอและการควบคุม

<details>
<summary><b>จอเสริม</b></summary>

จอเสริมบน Windows ใช้ [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) (MIT) เพิ่มและปิดได้ในหน้าตั้งค่าของแอป ครั้งละหนึ่งจอ สูงสุด 16 จอ แต่ละจอดูได้ครั้งละหนึ่งเครื่อง

จอเสริมบน Linux ไม่ต้องลงไดรเวอร์ ให้เครื่องที่ดูจอกดเพิ่มเอง ใช้ได้บน KDE Plasma 6, GNOME, Sway และ Hyprland จอจะหายไปเองเมื่อเลิกดู บน Sway และ Hyprland เจ้าของคอมต้องกดยอมให้แชร์จอนั้นก่อน ส่วน KDE ที่เก่ากว่า Plasma 6.8 ใช้ได้กับแพ็กเกจ Arch เท่านั้น

</details>

<details>
<summary><b>ซูมจอที่ดูอยู่</b></summary>

กางหรือบีบสองนิ้วบนจอหรือทัชแพดเพื่อซูมภาพ จอจริงของเครื่องนั้นไม่เปลี่ยน ใช้เมาส์ก็ซูมได้จากปุ่ม "เพิ่มเติม" หรือกด Ctrl+Alt+Shift พร้อมล้อเลื่อน ใน "ตัวชี้ ซูม และจอยเกม" เลือกได้ว่าให้ภาพเลื่อนตามเมื่อตัวชี้ถึงขอบ ให้ตัวชี้อยู่ตรงกลางตลอด หรือไม่ตาม

</details>

<details>
<summary><b>ปากกา หลายนิ้ว และจอยเกม</b></summary>

ตอนดูจอ Windows หรือ Linux ที่ให้คุมได้ ปากกาส่งน้ำหนักมือ ความเอียง และยางลบไปด้วย ในปุ่ม "เพิ่มเติม" เลือกส่งทุกนิ้ว (จอ Android ก็ได้ ตั้งแต่ Android 8) เปิดจอยบนหน้าจอมือถือ ปรับความเร็วตัวชี้ และหมุนเครื่องแทนก้านจอยได้ จอยบนหน้าจอเลือกแบบ Xbox, PlayStation, Nintendo หรือย้อนยุคได้ และกด "จัดปุ่มจอย" เพื่อย้าย ปรับขนาด ซ่อน หรือเพิ่มปุ่มเอง เกมจะเห็นเป็นจอย Xbox ทุกแบบ ตำแหน่งปุ่มจึงตรงกัน แต่สัญลักษณ์ในเกมเป็นของ Xbox จอยเกมที่ต่อกับเครื่องที่ดูใช้ได้เลยและสั่นตามเกม บนคอมกดจับเมาส์ไว้เล่นเกมได้ (ฝั่ง Linux ต้องเป็น Wayland)

</details>

<details>
<summary><b>ดูและคุม Android</b></summary>

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู Android จะถามอีกครั้ง ต้องเปิด Zero Link ค้างหน้าจอไว้ตอนนั้น
- คุมเครื่อง: ลงแอปฟรี [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) แล้วเริ่มด้วย "Start via Wireless debugging" ไม่ต้อง root และ Android 11 ขึ้นไปไม่ต้องใช้คอม แอปจะบอกทีละขั้น ต้องเริ่ม Shizuku ใหม่ทุกครั้งที่ปิดเปิดมือถือ พิมพ์ภาษาไทยแบบนี้จะผ่านคลิปบอร์ดของมือถือ ของที่คัดลอกค้างไว้จะหาย มือถือบางยี่ห้อ เช่น Xiaomi ต้องเปิด "USB debugging (Security settings)" ด้วย
- ส่งคลิปบอร์ดอัตโนมัติ: Android 10 ขึ้นไปส่งตอนเปิด Zero Link ถ้ามี Shizuku จะส่งทันทีจากทุกแอป ปุ่ม **ส่งคลิปบอร์ด** ใช้ส่งเองได้เสมอ
- ไม่อยากใช้ Shizuku หรืออยากส่งการแจ้งเตือนไปที่คอม: ใช้ไฟล์ `Android-Control` ดูวิธีลงใต้หัวข้อ Android ด้านบน คนส่วนใหญ่ไม่ต้องใช้

</details>

<details>
<summary><b>ดูและคุม iPhone กับ iPad</b></summary>

- ดูหน้าจอ: อนุญาตเครื่องนั้นในแอปก่อน พอมีคนขอดู iOS จะถามอีกครั้ง ต้องเปิด Zero Link ค้างไว้ตอนนั้น
- คุมเครื่อง: iOS ไม่ให้แอปแตะหรือพิมพ์แทน เครื่องที่ดูอยู่จึงทำหน้าที่เป็นอุปกรณ์บลูทูธ ใช้ได้จาก Windows, Linux และ Android ที่มีบลูทูธและอยู่ใกล้กัน จับคู่ในการตั้งค่าบลูทูธของ iPhone แล้วเปิด การช่วยการเข้าถึง > ซูม หรือ AssistiveTouch แอปจะบอกทีละขั้น บางเครื่องไม่รองรับ แอปจะบอกถ้าใช้ไม่ได้

</details>

<details>
<summary><b>ให้เครื่องอื่นคุม Linux</b></summary>

แพ็กเกจของ Arch ตั้งให้แล้ว ถ้าใช้ AppImage หรือ `.tar.gz` ให้รันครั้งเดียวแล้วล็อกอินใหม่

```bash
echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/70-zero-link-uinput.rules
echo uinput | sudo tee /etc/modules-load.d/zero-link.conf
```

</details>

<details>
<summary><b>คำถามผู้ดูแลระบบและหน้าจอล็อกของ Windows</b></summary>

ปกติ Windows ไม่ให้แอปไหนกดคำถามขอสิทธิ์ผู้ดูแลระบบหรือใช้หน้าจอล็อก ถ้าต้องการทำจากอุปกรณ์อื่น เปิดสวิตช์ “คำถามผู้ดูแลระบบและหน้าจอลงชื่อเข้าใช้” ในหน้าตั้งค่าของ Windows เครื่องนั้น (ปิดอยู่ตั้งแต่แรก และต้องติดตั้งแอปไว้ใน Program Files) หลังเปิดเครื่องใหม่ต้องลงชื่อเข้าใช้ที่เครื่องก่อนหนึ่งครั้ง เพราะแอปเริ่มทำงานหลังจากนั้น

</details>

### ใช้มือถือกับคอม

<details>
<summary><b>ใช้มือถือเป็นกล้องและไมค์ของคอม</b></summary>

เปิดได้จากทั้งสองฝั่ง: บนมือถือเลือกคอมแล้วกด "เป็นกล้องและไมค์ให้…" หรือเปิดสิทธิ์ "กล้องและไมค์" ให้คอมนั้นก่อน แล้วกดใช้จากคอม จากนั้นเลือกกล้องและไมค์ชื่อ `Zero Link` ในโปรแกรมที่จะใช้ มือถือบอกตลอดว่าใครใช้อยู่และหยุดได้ทันที ใช้ได้ทีละคอม

- Windows: กล้องต้องใช้ Windows 11 และลงแอปด้วยตัวติดตั้ง ส่วนไมค์ต้องลง VB-CABLE แล้วเลือกไมค์ชื่อ `CABLE Output`
- Linux: OBS ใช้ได้เลย Firefox ของบางดิสโทรต้องเปิด `media.webrtc.camera.allow-pipewire` ใน `about:config` ส่วน Chrome เปิดที่ `chrome://flags/#enable-webrtc-pipewire-camera` หรือลง v4l2loopback แล้วใช้ได้ทุกโปรแกรม
- iOS: ต้องเปิด Zero Link ค้างหน้าจอไว้ บน iPad ต้องเปิดเต็มจอ ส่วน Android พับแอปได้

</details>

<details>
<summary><b>Macro Deck (แผงปุ่มลัด)</b></summary>

กด "Macro Deck (แผงปุ่มลัด)" ในหน้าของคอมที่ต่ออยู่ แล้วแตะรูปดินสอเพื่อจัดปุ่มเอง ปุ่มหนึ่งกดคีย์บอร์ด พิมพ์ข้อความ คุมเพลงและเสียง ล็อกหรือปิดเครื่อง เปิดโปรแกรม ไฟล์ หรือเว็บ หรือทำหลายอย่างต่อกันได้ แต่ละอย่างใช้สิทธิ์ที่เปิดไว้บนคอมเครื่องนั้น การเปิดโปรแกรมต้องเปิดสิทธิ์ "เปิดเทอร์มินัล"

แผงเปลี่ยนหน้าเองตามโปรแกรมที่อยู่หน้าสุดได้ เมื่อเปิดสิทธิ์ "ระบบ" ใช้ได้บน Windows, KDE Plasma, Hyprland, Sway และ X11 ส่วน GNOME บน Wayland ไม่บอกแอปอื่นว่าโปรแกรมไหนอยู่หน้าสุด

ปุ่มที่ต้องมีเงื่อนไขหรือทำซ้ำ เขียนเป็นสคริปต์ [Rhai](https://rhai.rs/book/) ได้ ในหน้าแก้ไขมีคำสั่งทั้งหมดให้ดู สคริปต์ทำได้เท่าที่ปุ่มทำได้ และเปิดไฟล์หรือใช้เน็ตไม่ได้

</details>

<details>
<summary><b>คุมคอมโดยไม่เปิดจอ</b></summary>

เปิดสิทธิ์ "เพลงและเสียง" หรือ "ระบบ" บนคอมก่อน (Windows และ Linux) แล้วเครื่องอื่นคุมเพลง ปรับเสียงแยกโปรแกรม ดูการทำงานของเครื่อง ล็อก พักเครื่อง รีสตาร์ต และปิดเครื่องได้

ปลุกคอมที่ปิดอยู่ได้จาก Windows, Linux และ Android ต้องเปิด Wake-on-LAN ใน BIOS และในการ์ดแลนก่อน และสองเครื่องต้องเคยต่อกันหลังเปิดสิทธิ์ "ระบบ" แล้ว iOS ปลุกไม่ได้เพราะ Apple ไม่ให้แอปทั่วไปส่งแบบกระจายทั้งวง

บน Linux การล็อกใช้โปรแกรมล็อกจอที่ฟัง logind เช่นของ KDE กับ GNOME หรือ hypridle

</details>

<details>
<summary><b>การแจ้งเตือนของมือถือบนคอม</b></summary>

ใช้ไฟล์ `Android-Control` เปิดสิทธิ์ "การแจ้งเตือน" ให้เครื่องที่ต้องการ แล้วทำตามที่แอปบอก การแจ้งเตือนจะขึ้นบนคอม ปิดและตอบข้อความจากตรงนั้นได้ เลือกได้ว่าไม่ส่งของแอปไหน ถ้าเป็น Android 14 หรือเก่ากว่า แอป SMS จะปิดไว้ก่อนเพราะระบบไม่ซ่อนรหัส OTP การแจ้งเตือนของ iPhone ยังส่งไม่ได้

</details>

## ส่วนที่ต้องลงเอง

บางฟีเจอร์ใช้ของที่ไม่ได้แถมมากับแอป ลงเฉพาะอันที่ต้องใช้

<details>
<summary><b>ดูรายการทั้งหมด</b></summary>

| ระบบ | ใช้ทำอะไร | ต้องลง |
|---|---|---|
| Windows | ดูจอเครื่องอื่นด้วย HEVC (ถ้าไม่มี แอปใช้ H.264 แทน) | [HEVC Video Extensions](https://apps.microsoft.com/detail/9NMZLZ57R3T7) จาก Microsoft Store และการ์ดจอที่รองรับ |
| Windows | ให้จอยเกมของเครื่องอื่นใช้กับเกมบนคอมนี้ | [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases/latest) (BSD-3-Clause) ผู้พัฒนาเลิกดูแลแล้วแต่ยังใช้งานได้ |
| Windows | ใช้มือถือเป็นไมค์ | [VB-CABLE](https://vb-audio.com/Cable/) ไดรเวอร์ของ VB-Audio ใช้ส่วนตัวฟรี ใช้ในงานดู[เงื่อนไข](https://vb-audio.com/Services/licensing.htm) |
| Windows | ต่อ iPhone หรือ iPad ด้วยสาย | แอป [Apple Devices](https://apps.microsoft.com/detail/9np83lwlpz9k) หรือ iTunes (ของ Apple) |
| Linux | แชร์หน้าจอ | `xdg-desktop-portal` กับตัวที่ตรงกับเดสก์ท็อป (`-kde`, `-gnome`, `-hyprland`, `-wlr`) และ `gst-plugin-pipewire` |
| Linux | ดูและแชร์วิดีโอ (AppImage มีให้แล้ว) | ปลั๊กอิน H.264 ของ GStreamer เช่น `gst-plugins-bad`, `gst-plugin-va`, `gst-libav` |
| Linux | เก็บรหัสผ่าน SSH | `gnome-keyring` หรือ `kwallet` |
| Linux | ใช้มือถือเป็นกล้องในโปรแกรมที่ไม่รู้จักกล้องของ PipeWire เช่น Zoom, Discord, Chrome | [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback) (GPL-2.0) โมดูลของเคอร์เนล บน Arch คือ `v4l2loopback-dkms` |
| Linux | ใช้มือถือเป็นกล้องใน OBS, Firefox | `gst-plugin-pipewire` กับ `wireplumber` (AppImage มีตัวแรกให้แล้ว) |
| Linux | อยู่ใน tray เมื่อปิดหน้าต่าง | `libayatana-appindicator` |
| Linux | ให้เครื่องอื่นปรับเสียง | `pactl` (แพ็กเกจ `libpulse` บน Arch) |
| Linux | คุม iPhone หรือ iPad | [BlueZ](https://www.bluez.org/) (แพ็กเกจ `bluez`) แล้วเปิดด้วย `sudo systemctl enable --now bluetooth` |
| Linux | ให้เครื่องอื่นเปิดไฟล์และเว็บ | `xdg-utils` (MIT) |
| Android | ให้เครื่องอื่นคุม (ไฟล์ `Android-Control` ไม่ต้องใช้) และส่งคลิปบอร์ดทันทีจากทุกแอป | [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) (Apache-2.0) |
| ทุกระบบ | ลิงก์จากนอกบ้านเมื่อเราเตอร์เปิดพอร์ตไม่ได้ | VPN เช่น [Tailscale](https://tailscale.com/download) (BSD-3-Clause) หรือ [WireGuard](https://www.wireguard.com/install/) (GPL-2.0 และ MIT) |

</details>

## ความเป็นส่วนตัว

ไม่มีบัญชี ไม่มีตัวติดตาม และไม่มีเซิร์ฟเวอร์ของเรา อ่าน[นโยบายความเป็นส่วนตัว](PRIVACY.md)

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
