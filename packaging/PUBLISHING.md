# วิธีเอา Zero Link ขึ้นแต่ละที่

ไฟล์และระบบอัตโนมัติเตรียมไว้หมดแล้ว ที่เหลือคือสิ่งที่ต้องทำด้วยบัญชีของคุณเอง ไม่ต้องทำพร้อมกัน ที่ไหนยังไม่ได้ตั้งค่า ระบบจะข้ามที่นั้นไปเอง และรุ่นใหม่ยังออกบน GitHub ตามปกติ

ข้อมูลนี้ตรวจกับเว็บของแต่ละที่เมื่อ 24 ธันวาคม 2026

## ลำดับที่แนะนำ

| ลำดับ | ที่ | ค่าใช้จ่าย | ทำได้เมื่อไหร่ | ติดอะไรอยู่ |
|---|---|---|---|---|
| 1 | AppImage | ฟรี | ได้เลย ไม่ต้องทำอะไร | ไม่มี |
| 2 | AUR | ฟรี | ได้เลย | ไม่มี |
| 3 | winget | ฟรี | ได้เลย | ไม่มี |
| 4 | SignPath Foundation | ฟรี | สมัครเมื่อมีคนใช้และรู้จักบ้างแล้ว | โปรเจกต์เพิ่งเริ่ม 22 ธ.ค. 2026 มีโอกาสถูกปฏิเสธสูง |
| 5 | Microsoft Store | ฟรี (บัญชีบุคคล) | หลังมีลายเซ็น | ทุกไฟล์โปรแกรมต้องเซ็น รวมไฟล์ของ Flutter |
| 6 | Flathub | ฟรี | หลังออกจาก Beta และมีประวัติพอ | ห้ามใช้ AI เขียนไฟล์ manifest และห้าม AI ส่งให้ |
| 7 | Google Play | 25 ดอลลาร์ ครั้งเดียว | ได้เลย บัญชีบุคคลใหม่ต้องมีผู้ทดสอบ 12 คน นาน 14 วันก่อน | ทำตาม [android/play.md](android/play.md) |

ใส่ secret กับ variable ได้ที่หน้า repo บน GitHub: **Settings > Secrets and variables > Actions** ชื่อต้องตรงทุกตัวอักษร

| ชื่อ | ชนิด | ใช้กับ |
|---|---|---|
| `AUR_SSH_KEY` | Secret | AUR |
| `WINGET_TOKEN` | Secret | winget |
| `SIGNPATH_API_TOKEN` | Secret | SignPath |
| `SIGNPATH_ORGANIZATION_ID` | Variable | SignPath ใส่ตัวนี้เป็นตัวสุดท้าย เพราะใส่แล้วระบบเริ่มเซ็นทันที |

ก่อนเริ่ม ควรทำ 2 อย่างบน GitHub:

- เปิดยืนยันตัวตนสองชั้น (2FA) ให้บัญชี SignPath บังคับข้อนี้
- เปิด **Settings > General > Releases > Enable release immutability** ไฟล์ที่ปล่อยแล้วจะถูกแก้ไม่ได้ ซึ่ง Microsoft Store กับ winget ต้องการแบบนั้น

## 1. AppImage

ไม่ต้องทำอะไร ทุกรุ่นมี `ZeroLink-<เวอร์ชัน>-Linux-x86_64.AppImage` ให้เอง โปรแกรมจัดการ AppImage (เช่น AppImageUpdate) โหลดเฉพาะส่วนที่เปลี่ยนได้

- ใช้ได้ตั้งแต่ Ubuntu 24.04, Debian 13, Fedora 40 ต้องมี GTK 3 ในเครื่อง ถ้าขาดอะไรแอปจะบอก
- ถ้าจะให้เครื่องอื่นคุม ต้องเปิดสิทธิ์ `/dev/uinput` ครั้งเดียว วิธีอยู่ใน [README](../README.md)
- ไม่มีส่วนที่เป็น GPL อยู่ข้างใน ระบบตรวจทุกครั้งที่ build
- **ควรรู้:** ข้างในมีตัวแปลงวิดีโอ OpenH264 (ไลเซนส์ BSD) ไว้ใช้กับเครื่องที่การ์ดจอแปลงเองไม่ได้ ตัวโค้ดแจกได้ แต่ H.264 มีสิทธิบัตรในบางประเทศ และ Cisco จ่ายค่าสิทธิบัตรให้เฉพาะไฟล์ที่ผู้ใช้โหลดจาก Cisco เอง ([เงื่อนไข](https://www.openh264.org/BINARY_LICENSE.txt)) ถ้าไม่อยากเสี่ยง ลบคำว่า `openh264` และ `libopenh264.so.7` ใน `tools/appimage.sh` กับชื่อ `openh264dec openh264enc` ใน `tools/appimage-test.sh` แล้วเครื่องที่การ์ดจอแปลงไม่ได้จะดูและแชร์จอไม่ได้

## 2. AUR (Arch Linux)

ชื่อแพ็กเกจ: `zero-link-bin`

1. สมัครที่ <https://aur.archlinux.org/register>
2. สร้างกุญแจใหม่ไว้ใช้กับ AUR อย่างเดียว ไม่ต้องตั้งรหัส

   ```bash
   ssh-keygen -t ed25519 -N '' -C aur -f aur-key
   ```

3. เปิด **My Account** บน AUR แล้ววางข้อความใน `aur-key.pub` ลงช่อง **SSH Public Key**
4. สร้าง secret ชื่อ `AUR_SSH_KEY` แล้ววางข้อความทั้งหมดใน `aur-key` (ไฟล์ที่ไม่มี .pub)
5. ลบไฟล์ `aur-key` ในเครื่อง หรือเก็บไว้ในที่ปลอดภัย

**หลังจากนั้น:** ทุกรุ่นใหม่ ระบบใส่เวอร์ชันกับ SHA-256 แล้วส่งขึ้น AUR เอง ครั้งแรกจะสร้างแพ็กเกจให้ด้วย

**สิ่งที่คุณต้องดูแล:** อ่านความเห็นในหน้า AUR และตอบเมื่อมีคนแจ้งปัญหา

คนที่เคยลง `zero-link` จากไฟล์ใน GitHub รุ่น 0.2 จะถูกถามครั้งเดียวว่าให้เอาตัวเก่าออกไหม ให้ตอบ `y` ข้อมูลไม่หาย

## 3. winget

ชื่อแพ็กเกจ: `9TheeXD.ZeroLink` ผู้ใช้จะลงด้วย `winget install 9TheeXD.ZeroLink`

1. เปิด <https://github.com/microsoft/winget-pkgs> แล้วกด **Fork** ไม่ต้องเปลี่ยนชื่อ
2. สร้าง token ที่ **Settings ของบัญชี > Developer settings > Personal access tokens > Tokens (classic)** เลือกสิทธิ์ `public_repo` อย่างเดียว แบบ fine-grained ใช้ไม่ได้ ตั้งวันหมดอายุไว้แล้วจดวันต่ออายุ
3. สร้าง secret ชื่อ `WINGET_TOKEN` แล้ววาง token

**หลังจากนั้น:** ทุกรุ่นใหม่ ระบบเขียนไฟล์ manifest แล้วเปิด pull request ในชื่อคุณ ถ้าใส่ token หลังรุ่นออกไปแล้ว ให้กดส่งเองที่ **Actions > winget > Run workflow** ใส่เลขรุ่น เช่น `0.3.0`

**สิ่งที่คุณต้องทำ:**

- PR แรก บอตจะขอให้ยอมรับ CLA ของ Microsoft ให้ตอบตามที่บอตเขียนไว้
- รอคนของ winget ตรวจ แพ็กเกจใหม่ช้ากว่าปกติ ถ้าโดนติดป้ายว่าต้องแก้ ให้ดูใน PR
- ถ้า Microsoft Defender เตือนไฟล์ผิด ให้ส่งไฟล์ไปที่ <https://www.microsoft.com/wdsi/filesubmission>

## 4. SignPath Foundation (ลายเซ็นของ Windows)

เซ็นฟรีให้โปรเจกต์เปิดโค้ด ผลคือ Windows แสดงชื่อผู้เผยแพร่เป็น "SignPath Foundation" และ SmartScreen เตือนน้อยลงเมื่อมีคนใช้มากขึ้น

**ก่อนสมัคร:** [เงื่อนไขของเขา](https://signpath.org/terms.html) บอกว่าเซ็นให้โปรเจกต์ที่ไม่มีใครรู้จักไม่ได้ และต้องมีชื่อเสียงที่ตรวจสอบได้ ตอนนี้โปรเจกต์เพิ่งเริ่ม แนะนำให้ขึ้น AUR กับ winget ก่อน รอให้มีผู้ใช้ ดาว หรือคนพูดถึง แล้วค่อยสมัคร

สิ่งที่เขาขอและเตรียมให้แล้ว: ไลเซนส์ MIT, หน้า[นโยบายการเซ็นและความเป็นส่วนตัว](https://zerolink.yumistack.net/privacy/#signing) ที่ลิงก์จากหน้าแรกและ README, ตัวติดตั้งบอกเรื่อง firewall ก่อนลง, ถอนการติดตั้งได้หมด และทุกไฟล์มีชื่อกับเวอร์ชันตรงกัน

1. สมัครที่ <https://signpath.org/apply> ใส่ลิงก์ repo เว็บ และหน้านโยบายด้านบน
2. เมื่อได้รับเลือก ในเว็บ SignPath ให้ตั้งค่าดังนี้
   - เปิดยืนยันตัวตนสองชั้น
   - เพิ่ม Trusted build system แบบ **GitHub.com** แล้วลิงก์กับโปรเจกต์ และลง GitHub App ของ SignPath ใน repo
   - Project slug: `zero-link`
   - Signing policy slug: `release-signing` ให้คุณเป็น Approver
   - Artifact configuration สองอัน slug `app` และ `installer` คัดลอกจาก [`signpath/app.xml`](signpath/app.xml) และ [`signpath/installer.xml`](signpath/installer.xml)
   - สร้าง CI user ให้เป็น Submitter ของ policy นี้ แล้วสร้าง API token
3. สร้าง secret ชื่อ `SIGNPATH_API_TOKEN`
4. ลบประโยคที่บอกว่าไฟล์ยังไม่ได้เซ็นใน `docs/privacy/index.html` (ไทยและอังกฤษ) และใน README ส่วนข้อความที่ SignPath บังคับมีอยู่แล้ว
5. สร้าง variable ชื่อ `SIGNPATH_ORGANIZATION_ID` ใส่ Organization ID

**หลังจากนั้น ทุกรุ่นใหม่คุณต้องกดอนุมัติ 2 ครั้ง** ครั้งแรกคือโปรแกรมกับตัวถอนการติดตั้ง ครั้งที่สองคือตัวติดตั้ง ระบบรอครั้งละไม่เกิน 2 ชั่วโมง ถ้าไม่ทัน รุ่นนั้นจะยังไม่ออก ให้กด **Re-run failed jobs** ใน Actions แล้วอนุมัติใหม่

อยากหยุดเซ็น ให้ลบ variable `SIGNPATH_ORGANIZATION_ID`

## 5. Microsoft Store

**เลือกแบบ EXE** (ไม่ใช่ MSIX) เพราะแอปต้องเปิด firewall ลงไดรเวอร์จอเสริม และอัปเดตตัวเองได้ ถ้าใช้ MSIX ต้องตัดไดรเวอร์กับตัวอัปเดตออก แต่ได้ลายเซ็นฟรีจาก Microsoft

**ติดอยู่สองเรื่อง:**

- [นโยบายข้อ 10.2.9](https://learn.microsoft.com/windows/apps/publish/store-policies) ให้เซ็นทั้งตัวติดตั้งและทุกไฟล์โปรแกรมข้างใน แต่ SignPath Foundation เซ็นได้เฉพาะไฟล์ที่เราสร้างเอง ไฟล์ของ Flutter และปลั๊กอินบางตัว (เช่น `flutter_windows.dll`) จึงไม่มีลายเซ็น อาจไม่ผ่าน ถ้าไม่ผ่านมีสองทาง: ซื้อใบรับรองเอง (ราว 150-300 ดอลลาร์ต่อปี เซ็นได้ทุกไฟล์) หรือทำรุ่น MSIX ที่ไม่มีไดรเวอร์ ส่วน Azure Artifact Signing แบบบุคคลเปิดให้เฉพาะสหรัฐฯ กับแคนาดา
- ไดรเวอร์ที่ไม่ใช่ของ Microsoft ต้องแจ้งตอนส่ง และเขาพิจารณาเป็นรายกรณี ข้อความเตรียมไว้แล้ว

1. สมัครแบบบุคคลที่ <https://storedeveloper.microsoft.com> ฟรี ใช้บัตรประชาชนหรือพาสปอร์ตกับถ่ายรูปหน้า
2. ใน Partner Center กด **New product > EXE or MSI app** แล้วจองชื่อ `Zero Link`
3. คัดลอกทุกช่องจาก [`store/microsoft.md`](store/microsoft.md) และใส่รูปจากโฟลเดอร์เดียวกัน
4. ทำแบบสอบถามอายุ ตอบตามจริงว่าแอปส่งข้อมูลระหว่างผู้ใช้ได้
5. ใส่ข้อความ **Notes for certification** แล้วกดส่ง รอไม่เกินประมาณ 3 วันทำการ

**หลังจากนั้น:** คนที่ลงแล้วอัปเดตจากในแอปได้เอง ซึ่ง Store อนุญาต แต่คนที่ลงใหม่จะได้รุ่นที่คุณส่งไว้ เมื่อมีรุ่นใหญ่ให้เปลี่ยน Package URL เป็นเวอร์ชันใหม่แล้วส่งอีกครั้ง ส่วนนี้ไม่มีระบบอัตโนมัติ

## 6. Flathub

**ยังไม่ควรส่งตอนนี้** และมีส่วนที่ต้องเขียนเองโดยไม่ใช้ AI

[นโยบายเรื่อง AI ของ Flathub](https://docs.flathub.org/docs/for-app-authors/requirements#generative-ai-policy) เขียนว่า

> Submitters must disclose any AI-generated code, documentation, packaging, or other material they know or reasonably believe is included in the application or its Flathub packaging. The disclosure must identify the affected parts and approximate extent.
>
> Flathub manifests must not contain AI-generated or AI-assisted content. Disclosure does not exempt manifests from this restriction.
>
> AI tools or agents must not open or automate Flathub submission pull requests, or generate their commit messages, descriptions, review comments, or replies.
>
> Undisclosed or materially misrepresented AI-generated material [...] may result in rejection. Repeated violations may result in a permanent ban from future submissions and activities.

แปลว่า:

- ต้องบอกตรงๆ ว่าโค้ดส่วนใหญ่ เอกสาร และไฟล์แพ็กเกจของแอปนี้เขียนด้วย AI ประวัติของ repo ก็บอกอยู่แล้ว ผู้ตรวจปฏิเสธเพราะเหตุนี้ได้
- ไฟล์ manifest ต้องเขียนเองทั้งหมด ในโปรเจกต์นี้จึง**ตั้งใจไม่ใส่ให้** และอย่าให้ AI ช่วยเขียนหรือแก้
- PR ข้อความ และคำตอบผู้ตรวจ ต้องเขียนเอง

เรื่องอื่นที่ยังไม่ผ่าน:

- รับเฉพาะแอปที่มีประวัติการพัฒนาและมีคนใช้จริง แอปที่เพิ่งมีไม่นานมักไม่รับ
- รับเฉพาะรุ่นเสถียร ตอนนี้ยังเป็น Beta
- ต้อง build จากโค้ดโดยไม่ใช้เน็ต เอกสารของ Flathub แนะนำเครื่องมือ [flatpak-flutter](https://github.com/TheAppgineer/flatpak-flutter) และ [flatpak-cargo-generator](https://github.com/flatpak/flatpak-builder-tools)

**ที่เตรียมไว้ให้แล้วในฝั่งแอป** (เขียนด้วย AI ต้องแจ้งด้วย): ไฟล์ metainfo และ desktop ใน [`linux/`](linux/) รหัสแอป `net.yumistack.zerolink` และแอปรู้เองเมื่ออยู่ใน Flatpak แล้วซ่อนสิ่งที่ทำไม่ได้ คือให้เครื่องอื่นใช้เทอร์มินัลหรือไฟล์ของเครื่องนี้ และการถามรุ่นใหม่จาก GitHub ส่วนการให้เครื่องอื่นคุมจะมีเฉพาะเมื่อแอปเห็น `/dev/uinput`

เมื่อพร้อม:

1. อ่าน[ข้อกำหนด](https://docs.flathub.org/docs/for-app-authors/requirements)กับ[วิธีส่ง](https://docs.flathub.org/docs/for-app-authors/submission) แล้วเขียน manifest เอง และทดสอบในเครื่อง
2. ส่ง PR เอง พร้อมแจ้งเรื่อง AI
3. พิสูจน์ว่าโดเมนเป็นของคุณ โดยวางไฟล์ที่ได้จาก Flathub ไว้ที่ `https://yumistack.net/.well-known/org.flathub.VerifiedApps.txt`

## เมื่อปล่อยรุ่นใหม่ มีอะไรเกิดขึ้นเอง

1. merge เข้า `main` ระบบคิดเลขเวอร์ชัน แล้ว build และทดสอบทุกระบบ
2. ถ้าเปิด SignPath ไว้ ระบบรอคุณอนุมัติ 2 ครั้ง
3. ออก GitHub Release พร้อม `SHA256SUMS.txt`
4. ส่ง winget ถ้ามี `WINGET_TOKEN` และส่ง AUR ถ้ามี `AUR_SSH_KEY`

ถ้าข้อ 4 พัง รุ่นบน GitHub ออกไปแล้วและไม่เสีย ส่ง winget ซ้ำได้ที่ **Actions > winget > Run workflow** แล้วใส่เลขรุ่น ส่วน AUR รุ่นถัดไปจะส่งให้ใหม่เอง
