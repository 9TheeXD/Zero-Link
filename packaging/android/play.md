# ลง Google Play

ไฟล์ที่ใช้คือ `ZeroLink-<เวอร์ชัน>-Android-Play.aab` จากหน้า [Releases](https://github.com/9TheeXD/Zero-Link/releases) ทุกรุ่นมีให้ ตัวนี้ทำได้เหมือน `-Android-Control.apk` (คุมเครื่องได้ ส่งการแจ้งเตือนได้) ต่างกันแค่ไม่อัปเดตตัวเอง เพราะ Google Play ห้าม

ตรวจกฎเมื่อธันวาคม 2026 ชื่อเมนูใน Play Console เปลี่ยนได้ ถ้าหาไม่เจอให้ค้นในช่องค้นหาของ Play Console

## 1. สร้างแอป

1. เปิด [Play Console](https://play.google.com/console) แล้วกด **Create app** (ค่าสมัครครั้งเดียว 25 ดอลลาร์)
2. App name `Zero Link`, Default language `Thai`, ประเภท **App**, **Free**
3. ห้ามเปลี่ยนชื่อแพ็กเกจ `net.yumistack.zerolink`

## 2. ใช้กุญแจเดิม ทำก่อนปล่อยรุ่นแรก

ถ้าไม่ทำข้อนี้ Google จะสร้างกุญแจใหม่ให้ แอปจาก Play กับไฟล์จาก GitHub จะกลายเป็นคนละตัวในสายตาของ Android คนที่ลงจาก GitHub ไว้ต้องถอนก่อน และเครื่องที่จับคู่ไว้จะหายหมด **หลังปล่อยรุ่นแรกแบบ open testing หรือ production แล้ว เปลี่ยนเป็นกุญแจเดิมไม่ได้อีก**

1. ไปที่ **Protected with Play > Play Store distribution > Go to Play app signing** แล้วกด **Change key**
2. เลือกส่งกุญแจจาก Java keystore หน้าเว็บจะให้โหลด `pepk.jar` กับกุญแจเข้ารหัส และบอกคำสั่งที่ต้องรัน ให้รันบนเครื่องตัวเอง ใช้ไฟล์กุญแจเดิม (ไฟล์เดียวกับที่อยู่ใน secret `ANDROID_KEYSTORE_B64`) alias คือ `zerolink`
3. อัปโหลด `.zip` ที่ได้ แล้วเทียบค่า SHA-256 ในหน้านั้นกับของไฟล์ `.apk` ที่ปล่อยไปแล้ว ต้องตรงกัน:

   ```bash
   apksigner verify --print-certs ZeroLink-<เวอร์ชัน>-Android.apk
   ```

กุญแจต้องเป็น RSA 2048 บิตขึ้นไป ถ้าไม่ใช่ Google จะไม่รับ และต้องใช้กุญแจใหม่ของ Google แทน อย่าส่งไฟล์กุญแจหรือรหัสผ่านให้ใคร Play Console ต้องการแค่ไฟล์ `.zip` ที่เข้ารหัสแล้ว

## 3. App content

| หัวข้อ | ตอบ |
|---|---|
| Privacy policy | `https://zerolink.yumistack.net/privacy/` |
| Ads | No |
| App access | เลือกว่าใช้ได้ทั้งหมดโดยไม่ต้องล็อกอิน แล้วใส่หมายเหตุด้านล่าง |
| Content rating | ประเภท Utility ตอบ No ทุกข้อ ยกเว้นข้อที่ถามว่าผู้ใช้ส่งข้อมูลถึงกันได้ไหม ตอบ Yes (ส่งไฟล์ให้เครื่องที่จับคู่) |
| Target audience | 18 ขึ้นไป (ถ้าเลือกอายุน้อยกว่านี้จะมีกฎเพิ่ม) |
| News, Government, Health, Financial | No ทั้งหมด |
| Data safety | ดูข้อ 4 |
| Accessibility API | ดูข้อ 5 |
| Foreground service | ดูข้อ 6 |

หมายเหตุสำหรับผู้ตรวจ (App access):

> No account or login. The app links two devices in the same network, so testing needs a second one: install Zero Link for Windows, Linux or Android from https://github.com/9TheeXD/Zero-Link/releases, open it on both, choose the other device under “Nearby” and type the 6 digits it shows. Then choose the device in the list on the phone and turn on what it may do.

## 4. Data safety

- Does your app collect or share any of the required user data types? **No**

ตอบแบบนี้ได้จริง เพราะ:

- ข้อมูลวิ่งตรงระหว่างเครื่องที่ผู้ใช้จับคู่เอง และเข้ารหัสจนมีแค่สองเครื่องนั้นอ่านได้ Google ไม่นับว่าเป็นการเก็บ (ข้อยกเว้น end-to-end encryption) ผู้พัฒนาไม่มีเซิร์ฟเวอร์
- SSH ต่อไปเซิร์ฟเวอร์ที่ผู้ใช้เพิ่มเองเท่านั้น
- ตัวอ่าน QR ของ Google (ML Kit) ปกติจะส่งสถิติการใช้งานให้ Google แอปนี้ปิดส่วนที่ส่งไว้แล้ว และ CI ตรวจทุกรุ่น ถ้าวันหนึ่งเอาส่วนที่ปิดออก ต้องกลับมาตอบว่าเก็บ *Diagnostics* และ *Device or other IDs*

## 5. Accessibility API

แอปนี้**ไม่ใช่**เครื่องมือช่วยผู้พิการ จึงต้องแจ้งเหตุผล (เลือกว่าใช้เพื่อ *App functionality*)

> Zero Link lets its owner control this phone or tablet from their own computer, phone or tablet in the same network. The accessibility service performs the taps, swipes and system buttons the owner makes on the other device, and puts the text they type into the text field that has the cursor. It works only for devices the owner paired and gave the “Control this device” permission, which is off at first. It reads nothing but that text field, stores nothing and sends nothing to the developer or to third parties. There is no other public API to do this. Nothing is done by itself, and there is no AI agent.

ต้องแนบวิดีโอ (ลิงก์ YouTube แบบ unlisted ได้) ถ่ายให้เห็นตามลำดับ:

1. เปิดแอป เลือกเครื่องที่จับคู่ แล้วเปิดสิทธิ์ **ควบคุมเครื่องนี้**
2. กด **เปิดการตั้งค่าของ Android** ให้เห็นข้อความขอความยินยอมครบทั้งหน้า แล้วกด **ยกเลิก** จะเห็นว่าไม่มีอะไรเปิด
3. กดอีกครั้ง คราวนี้กด **ยอมรับและเปิดการตั้งค่า** แล้วเปิด Zero Link ในหน้าของ Android
4. คุมเครื่องนั้นจากคอม แตะ ปัด และพิมพ์ให้เห็น

## 6. Foreground service

ต้องแจ้งสองชนิด แต่ละชนิดขอวิดีโอสั้นๆ

**connectedDevice** เลือกกรณีการสื่อสารกับอุปกรณ์อื่น

> Keeps the encrypted link to the owner's other devices open while the app is not on the screen, so that a screen being viewed, a file transfer or an SSH session does not break off. The user starts it by linking a device, a notification names the device and has a Disconnect button, and it ends with the link. If it were deferred or interrupted, the link and whatever runs over it would be lost.

วิดีโอ: ต่อกับอีกเครื่อง กดปุ่ม Home ให้เห็นการแจ้งเตือนว่ายังต่ออยู่ แล้วกด **ตัดการเชื่อมต่อ** ในการแจ้งเตือน

**mediaProjection** เลือกกรณีการแสดงหน้าจอบนอุปกรณ์อื่น

> Shows this screen on another device of the owner. It starts only after the owner allowed that device in the app and agreed in Android's own question, and a notification has a button to stop it. If it were deferred or interrupted, the other device would see nothing.

วิดีโอ: กดดูหน้าจอจากคอม ตอบคำถามของ Android ให้เห็นภาพบนคอม แล้วกด **หยุดแชร์หน้าจอ** ในการแจ้งเตือน

## 7. การเข้าถึงการแจ้งเตือน

ตอนนี้ Play Console ไม่มีแบบฟอร์มแยกสำหรับเรื่องนี้ ถ้ามีหัวข้อขึ้นมา ให้ใช้ข้อความนี้

> With the owner's consent, Zero Link shows the notifications of this phone on the owner's own linked devices, where they can be read, dismissed and answered. The owner chooses the device and which apps are left out. Notifications go only to those devices, encrypted, while they are linked. They are not stored, and not sent to the developer or to third parties. Secret, ongoing and media notifications are never sent.

แอปแสดงข้อความขอความยินยอมก่อนเปิดหน้าของ Android แล้วเหมือนข้อ 5

## 8. หน้าร้าน

Category **Tools** รูปที่ต้องเตรียม: ไอคอน 512×512 (ใช้ `apps/zero_link/assets/icon/icon.png` ได้เลย), Feature graphic 1024×500 และภาพหน้าจอมือถืออย่างน้อย 2 ภาพ ต้องเขียนเรื่องการช่วยเหลือพิเศษไว้ในคำอธิบายด้วย ข้อความด้านล่างมีให้แล้ว

### ไทย

**Short description** (ไม่เกิน 80 ตัวอักษร)

> ดูและคุมจอคอม ส่งไฟล์ ใช้ SSH ต่อตรงในวง LAN ไม่ต้องมีบัญชี

**Full description**

> Zero Link เชื่อมมือถือ แท็บเล็ต และคอมของคุณเข้าด้วยกันโดยตรงในวง LAN เข้ารหัสตลอดทาง ไม่ต้องสมัคร ไม่ผ่านเซิร์ฟเวอร์กลาง ไม่มีโฆษณา
>
> • ดูและคุมจอคอม Windows และ Linux จากมือถือ พร้อมเสียง
> • ให้คอมหรือเครื่องอื่นของคุณดูและคุมเครื่องนี้
> • ส่งไฟล์ และคัดลอกข้อความหรือรูปจากเครื่องหนึ่งไปวางอีกเครื่อง
> • อ่านและตอบการแจ้งเตือนของมือถือบนคอม
> • SSH, SFTP และเทอร์มินัลภาษาไทยที่ต่อกลับเองเมื่อเน็ตหลุด
>
> คุณเลือกเองว่าเครื่องไหนทำอะไรได้ ทุกสิทธิ์ปิดไว้จนกว่าจะเปิด ต้องลง Zero Link บนอีกเครื่องด้วย โหลดได้ที่ zerolink.yumistack.net
>
> บริการการช่วยเหลือพิเศษ: ถ้าคุณอนุญาตให้เครื่องอื่นคุมเครื่องนี้ Zero Link จะใช้บริการนี้แตะ ปัด และพิมพ์แทนคุณ สิ่งเดียวที่อ่านคือช่องข้อความที่กำลังพิมพ์ ไม่บันทึกและไม่ส่งให้ใคร ถ้าไม่เปิด อย่างอื่นยังใช้ได้ครบ
>
> แอปนี้เป็นโอเพนซอร์ส: github.com/9TheeXD/Zero-Link

### English

**Short description**

> See and control your PC, send files, use SSH. Over your own LAN, no account.

**Full description**

> Zero Link joins your phones, tablets and computers directly over your own network. Encrypted all the way, with no account, no server in between and no ads.
>
> • See and control the screen of a Windows or Linux PC from your phone, with sound
> • Let your PC or another device see and control this one
> • Send files, and copy text or a picture on one device and paste it on another
> • Read and answer the notifications of your phone on your PC
> • SSH, SFTP and a terminal that reconnects by itself
>
> You choose what each device may do, and everything is off until you turn it on. The other device needs Zero Link too: zerolink.yumistack.net
>
> Accessibility service: if you let another device control this one, Zero Link uses Android's accessibility service to tap, swipe and type for you. It reads only the text field being typed into, stores nothing and sends it to nobody. Without it, everything else still works.
>
> Open source: github.com/9TheeXD/Zero-Link

## 9. ปล่อย

1. **Test and release > Testing > Internal testing** สร้างรุ่น อัปโหลด `.aab` แล้วลงจากลิงก์ที่ได้เพื่อลองจริงก่อน
2. บัญชีบุคคลที่สร้างหลัง 13 พฤศจิกายน 2023 ต้องทำ closed testing ให้มีผู้ทดสอบอย่างน้อย 12 คนติดต่อกัน 14 วันก่อน ถึงจะขอขึ้น production ได้
3. จากนั้นสร้างรุ่นใน **Production**

รุ่นต่อไปแค่อัปโหลด `.aab` ใหม่จาก Releases เลขเวอร์ชันเพิ่มเองทุกครั้ง

## สิ่งที่ต้องดูต่อ

- 31 สิงหาคม 2027 เป็นต้นไป Google น่าจะบังคับ target API 37 เหมือนที่ขยับทุกปี ตอนนั้นแอปต้องขอสิทธิ์ `ACCESS_LOCAL_NETWORK` และแจ้งเหตุผลใน Play Console ด้วย ไม่อย่างนั้นจะต่อกับเครื่องอื่นใน LAN ไม่ได้
- 15 กุมภาพันธ์ 2027 Google เริ่มเข้มเรื่องแรมและขนาดโค้ด ดูที่หน้า **Android vitals**
- ไฟล์ `.aab` มี arm64 และ x86_64 มือถือ 32 บิตจะไม่เห็นแอปใน Play เหมือนที่ไฟล์จาก GitHub ลงไม่ได้
