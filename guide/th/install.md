# ติดตั้ง Zero Link

เลือกระบบของคุณ ไฟล์ทั้งหมดโหลดฟรีจาก GitHub Releases

## Windows

ใช้ได้กับ Windows 10 และ 11 เปิดเทอร์มินัลแล้วพิมพ์:

```
winget install zerolink
```

ถ้าหาไม่เจอ ให้ใช้ชื่อเต็ม:

```
winget install --id 9TheeXD.ZeroLink -e
```

หรือโหลดไฟล์จาก [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases):

- `ZeroLink-…-Windows.exe` คือตัวติดตั้ง เปิดไฟร์วอลล์ให้แอปนี้แอปเดียว และเฉพาะเครือข่ายในบ้าน
- `ZeroLink-…-Windows-Portable.zip` ไม่ต้องติดตั้ง แตกไฟล์แล้วเปิด `zero_link.exe` พอแอปถามเรื่องไฟร์วอลล์ให้กด [[firewallAllow]]

!!! note
    ไฟล์ยังไม่ได้เซ็น Windows SmartScreen จึงเตือนตอนเปิด ให้เลือก "More info" แล้วกด "Run anyway" ถ้าอยากตรวจว่าไฟล์ถูกต้อง เทียบกับ `SHA256SUMS.txt` ที่อยู่ข้างกัน

ถ้าจะใช้มือถือเป็น[กล้องของคอม](camera) หรือกด[คำถามผู้ดูแลระบบ](windows-admin)จากเครื่องอื่น ให้ใช้ตัวติดตั้ง ไม่ใช่ zip

## Android

ใช้ได้กับ Android 7 ขึ้นไป บนเครื่อง arm64

1. โหลด `ZeroLink-…-Android.apk` จาก [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases)
2. แตะไฟล์ อนุญาตให้ติดตั้งแอปจากแหล่งนี้ แล้วติดตั้ง

คนส่วนใหญ่ใช้ไฟล์นี้ เครื่องอื่นคุมมือถือได้ผ่านแอปฟรีชื่อ [Shizuku](android#control-it-with-shizuku)

### ตัวเต็ม Android-Control

คุมได้โดยไม่ต้องใช้ Shizuku เพราะใช้การช่วยเหลือพิเศษ (Accessibility) ของ Android และ[ส่งการแจ้งเตือนไปที่คอม](notifications)ได้ Google บล็อกไฟล์แบบนี้ถ้าเปิดบนมือถือ จึงต้องลงจากคอม

1. บนมือถือ เปิด การตั้งค่า > เกี่ยวกับโทรศัพท์ แตะ "หมายเลขบิลด์" 7 ครั้ง แล้วเปิด "การแก้ไขข้อบกพร่อง USB" (USB debugging) ในตัวเลือกสำหรับนักพัฒนา
2. บนคอม ลง adb แล้วเปิดเทอร์มินัลใหม่ Windows: `winget install Google.PlatformTools` Arch: `sudo pacman -S android-tools` Ubuntu หรือ Debian: `sudo apt install adb`
3. เสียบสาย USB พิมพ์ `adb devices` แล้วกด "อนุญาต" บนมือถือ
4. โหลด `ZeroLink-…-Android-Control.apk` แล้วพิมพ์บรรทัดข้างล่างในโฟลเดอร์นั้น เปลี่ยน X.Y.Z เป็นเลขรุ่นจริง
5. เปิดแอป แล้วทำตามที่แอปบอกเพื่อเปิดการช่วยเหลือพิเศษ

```
adb install -r ZeroLink-X.Y.Z-Android-Control.apk
```

ไฟล์นี้จะแทนที่แอปตัวปกติ และเครื่องที่จับคู่ไว้ยังอยู่ ถ้า adb ขึ้น `INSTALL_FAILED_UPDATE_INCOMPATIBLE` ให้ลบแอปเดิมก่อน

## iPhone และ iPad

แอปไม่ได้อยู่ใน App Store ต้องใช้เครื่องมือที่ลงแอปจากไฟล์

1. ตั้งค่า [SideStore](https://sidestore.io), [AltStore](https://altstore.io) หรือ [Sideloadly](https://sideloadly.io)
2. โหลด `ZeroLink-…-iOS.ipa` จาก [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วเปิดด้วยเครื่องมือนั้น
3. ถ้าถามเรื่อง App Extensions ให้เลือก "Keep App Extensions" ไม่อย่างนั้นเครื่องนี้จะแชร์หน้าจอไม่ได้

Apple ID ฟรีลงแอปแบบนี้ได้ 3 แอปพร้อมกัน รวมตัวเครื่องมือเอง และต้องต่ออายุทุก 7 วัน

## Linux

### Arch และดิสโทรที่ใช้ pacman

โหลด `ZeroLink-…-Arch.pkg.tar.zst` จาก [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases) แล้วพิมพ์ในโฟลเดอร์นั้น:

```
sudo pacman -U ZeroLink-*-Arch.pkg.tar.zst
```

### Ubuntu, Debian, Fedora

AppImage ใช้ได้กับ Ubuntu 24.04, Debian 13 และ Fedora 40 ขึ้นไป โหลด `ZeroLink-…-Linux-x86_64.AppImage` แล้วพิมพ์ในโฟลเดอร์นั้น:

```
chmod +x ZeroLink-*.AppImage
./ZeroLink-*.AppImage
```

ใช้ `ZeroLink-…-Linux.tar.gz` ก็ได้ ต้องมี GTK 3 และ GStreamer 1.22 ขึ้นไป

### ให้เครื่องอื่นควบคุมคอมนี้

แพ็กเกจของ Arch ตั้งให้แล้ว ถ้าใช้ AppImage หรือ `.tar.gz` ให้รันครั้งเดียวแล้วล็อกอินใหม่:

```
echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/70-zero-link-uinput.rules
echo uinput | sudo tee /etc/modules-load.d/zero-link.conf
```

## หลังติดตั้ง

เปิด[[settings]] แล้วกด [[checkNow]] ใต้หัวข้อ [[checkDevice]] แอปจะดูทุกอย่างที่ฟีเจอร์ต้องใช้จากระบบ ถ้าขาดอะไรจะมีปุ่มแก้ให้ หรือเปิดหน้าที่ต้องไป

![หน้าตรวจเครื่องนี้บน Windows](checks)

ไดรเวอร์และโปรแกรมที่บางฟีเจอร์ต้องใช้ อยู่ในหน้า[สิ่งที่ต้องลงเอง](extras)

## อัปเดต

แอปดูว่ามีรุ่นใหม่หรือไม่ไม่เกินวันละครั้ง บน Windows และ Android กด [[updateNow]] แล้วแอปจะโหลด ตรวจไฟล์ และติดตั้งให้ ระบบอื่นแอปจะพาไปหน้าโหลด

## ถอนการติดตั้ง

- Windows: การตั้งค่า > แอป > Zero Link > ถอนการติดตั้ง ไดรเวอร์จอเสริมจะถูกถอนด้วยถ้าแอปเป็นคนลง
- Android, iPhone และ iPad: ลบเหมือนแอปทั่วไป
- Arch: `sudo pacman -R zero-link-bin` ส่วน AppImage ลบไฟล์ได้เลย
