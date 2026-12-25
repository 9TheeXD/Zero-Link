# ลง Google Play

ไฟล์ที่ใช้คือ `GooglePlay-ZeroLink-<เวอร์ชัน>.aab` อยู่ในหน้า **Actions** ของ GitHub เท่านั้น เปิดรอบล่าสุดของ branch `main` แล้วเลื่อนลงไปที่ **Artifacts** ต้องล็อกอิน GitHub ก่อน ไฟล์นี้ไม่อยู่ในหน้า Releases คนทั่วไปจะได้ไม่สับสน

| ไฟล์ | คุมเครื่องนี้ | การแจ้งเตือน | อัปเดต |
|---|---|---|---|
| `-Android.apk` | ผ่าน Shizuku | ไม่มี | ในแอป |
| `-Android-Control.apk` | การช่วยเหลือพิเศษ | มี | ในแอป |
| `GooglePlay-….aab` | ผ่าน Shizuku | มี | Google Play |

ตัวของ Play ไม่มีบริการการช่วยเหลือพิเศษ ไม่มีลิงก์ไป GitHub หรือไฟล์ `.apk` และไม่พูดถึงรุ่นอื่น CI ตรวจทุกครั้ง

ตรวจกฎเมื่อธันวาคม 2026 ชื่อเมนูใน Play Console เปลี่ยนได้ ถ้าหาไม่เจอให้ค้นในช่องค้นหาของ Play Console

## 1. สร้างแอป

1. เปิด [Play Console](https://play.google.com/console) แล้วกด **Create app** (ค่าสมัครครั้งเดียว 25 ดอลลาร์)
2. App name `Zero Link`, Default language `English (United States)`, ประเภท **App**, **Free**
3. ห้ามเปลี่ยนชื่อแพ็กเกจ `net.yumistack.zerolink`

## 2. ใช้กุญแจเดิม ทำก่อนปล่อยรุ่นแรก

ถ้าไม่ทำข้อนี้ Google จะสร้างกุญแจใหม่ให้ แอปจาก Play กับไฟล์ `.apk` จะกลายเป็นคนละตัวในสายตาของ Android คนที่ลงจาก GitHub ไว้ต้องถอนก่อน และเครื่องที่จับคู่ไว้จะหายหมด **หลังปล่อยรุ่นแรกแบบ open testing หรือ production แล้ว เปลี่ยนเป็นกุญแจเดิมไม่ได้อีก**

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
| Accessibility API | ไม่ต้องแจ้ง แอปไม่มี |
| Foreground service | ดูข้อ 5 |

หมายเหตุสำหรับผู้ตรวจ (App access):

> No account or login. The app links two devices in the same network, so testing needs a second one: install Zero Link for Windows or Linux from https://zerolink.yumistack.net, open it on both, choose the other device under “Nearby” and type the 6 digits it shows. Then choose the device in the list on the phone and turn on what it may do. Controlling the phone also needs the app Shizuku from Google Play. Everything else works without it.

## 4. Data safety

- Does your app collect or share any of the required user data types? **No**

ตอบแบบนี้ได้จริง เพราะ:

- ข้อมูลวิ่งตรงระหว่างเครื่องที่ผู้ใช้จับคู่เอง และเข้ารหัสจนมีแค่สองเครื่องนั้นอ่านได้ Google ไม่นับว่าเป็นการเก็บ (ข้อยกเว้น end-to-end encryption) ผู้พัฒนาไม่มีเซิร์ฟเวอร์
- SSH ต่อไปเซิร์ฟเวอร์ที่ผู้ใช้เพิ่มเองเท่านั้น
- ตัวอ่าน QR ของ Google (ML Kit) ปกติจะส่งสถิติการใช้งานให้ Google แอปนี้ปิดส่วนที่ส่งไว้แล้ว และ CI ตรวจทุกรุ่น ถ้าวันหนึ่งเอาส่วนที่ปิดออก ต้องกลับมาตอบว่าเก็บ *Diagnostics* และ *Device or other IDs*

## 5. Foreground service

ต้องแจ้งสี่ชนิด แต่ละชนิดขอวิดีโอสั้นๆ

**connectedDevice** เลือกกรณีการสื่อสารกับอุปกรณ์อื่น

> Keeps the encrypted link to the owner's other devices open while the app is not on the screen, so that a screen being viewed, a file transfer or an SSH session does not break off. The user starts it by linking a device, a notification names the device and has a Disconnect button, and it ends with the link. If it were deferred or interrupted, the link and whatever runs over it would be lost.

วิดีโอ: ต่อกับอีกเครื่อง กดปุ่ม Home ให้เห็นการแจ้งเตือนว่ายังต่ออยู่ แล้วกด **ตัดการเชื่อมต่อ** ในการแจ้งเตือน

**mediaProjection** เลือกกรณีการแสดงหน้าจอบนอุปกรณ์อื่น

> Shows this screen on another device of the owner. It starts only after the owner allowed that device in the app and agreed in Android's own question, and a notification has a button to stop it. If it were deferred or interrupted, the other device would see nothing.

วิดีโอ: กดดูหน้าจอจากคอม ตอบคำถามของ Android ให้เห็นภาพบนคอม แล้วกด **หยุดแชร์หน้าจอ** ในการแจ้งเตือน

**camera** และ **microphone** เลือกกรณีการใช้กล้องและไมค์ต่อเนื่องตอนแอปไม่ได้อยู่บนจอ (วิดีโอเดียวใช้ได้ทั้งสองข้อ)

> Lets the owner use this phone as the camera and, if turned on, the microphone of their own linked computer. It starts only after the owner allowed that computer in the app and agreed on this phone, a notification says so all the time, and one tap stops it. If it were deferred or interrupted, the computer's call or recording would lose its picture and sound.

วิดีโอ: เปิดใช้มือถือเป็นกล้องและไมค์จากคอม ให้เห็นภาพบนคอมและการแจ้งเตือนบนมือถือ แล้วกดหยุด

## 6. การเข้าถึงการแจ้งเตือน

ธันวาคม 2026 นโยบาย *Permissions and APIs that Access Sensitive Information* ไม่มีหัวข้อเรื่องนี้ และไม่มีแบบฟอร์มให้แจ้ง สิ่งที่ใช้คือนโยบาย *User Data*: ต้องบอกในแอปก่อนว่าอ่านอะไรและส่งไปไหน แล้วให้ผู้ใช้กดยอมรับ แอปทำครบแล้ว แต่ผู้ตรวจดูเรื่องนี้ละเอียดกว่าแอปทั่วไปได้

ถ้าถูกปฏิเสธเพราะข้อนี้ ลบ `--dart-define=NOTICES=true` ในบรรทัด `build appbundle` ของ `.github/workflows/build.yml` ฟีเจอร์และสิทธิ์จะหายไปทั้งหมด อย่างอื่นเหมือนเดิม

ถ้ามีหัวข้อขึ้นมาให้แจ้ง ใช้ข้อความนี้

> With the owner's consent, Zero Link shows the notifications of this phone on the owner's own linked devices, where they can be read, dismissed and answered. The owner chooses the device and which apps are left out. Notifications go only to those devices, encrypted, while they are linked. They are not stored, and not sent to the developer or to third parties. Secret, ongoing and media notifications are never sent.

## 7. Shizuku

ไม่มีแบบฟอร์มให้แจ้ง แอปอื่นใน Play ก็ใช้ Shizuku (ตัวมันเองก็อยู่ใน Play) ถ้าผู้ตรวจถาม ใช้ข้อความนี้

> Both uses are optional and off. If the owner installs Shizuku, starts it and allows Zero Link there, Zero Link uses Android's shell permission for two things. (1) To inject the taps, swipes and keys that the owner makes on their own paired device, only while that device controls this one. (2) To hear of text or a picture that the owner copies, only while a paired device is linked for which the owner turned on “Send the clipboard automatically”, on both devices. It goes only to that device, encrypted, and is not stored here or sent to the developer. Clips marked as sensitive are not read. It reads nothing from the screen and downloads no code.

## 8. หน้าร้าน

Category **Tools** รูปที่ต้องเตรียม: ไอคอน 512×512 (ใช้ `apps/zero_link/assets/icon/icon.png` ได้เลย), Feature graphic 1024×500 และภาพหน้าจอมือถืออย่างน้อย 2 ภาพ ข้อความด้านล่างมีให้แล้ว

### English (ภาษาหลัก)

**Short description**

> See and control your PC, send files, use SSH. Over your own LAN, no account.

**Full description**

> Zero Link joins your phones, tablets and computers directly over your own network. Encrypted all the way, with no account, no server in between and no ads.
>
> • See and control the screen of a Windows or Linux PC from your phone, with sound
> • Let your PC or another device see this one, and control it with the free app Shizuku
> • Send files, and copy text or a picture on one device and paste it on another
> • Read and answer the notifications of your phone on your PC
> • SSH, SFTP and a terminal that reconnects by itself
>
> You choose what each device may do, and everything is off until you turn it on. The other device needs Zero Link too: zerolink.yumistack.net

### ไทย (เพิ่มที่ **Manage translations**)

**Short description** (ไม่เกิน 80 ตัวอักษร)

> ดูและคุมจอคอม ส่งไฟล์ ใช้ SSH ต่อตรงในวง LAN ไม่ต้องมีบัญชี

**Full description**

> Zero Link เชื่อมมือถือ แท็บเล็ต และคอมของคุณเข้าด้วยกันโดยตรงในวง LAN เข้ารหัสตลอดทาง ไม่ต้องสมัคร ไม่ผ่านเซิร์ฟเวอร์กลาง ไม่มีโฆษณา
>
> • ดูและคุมจอคอม Windows และ Linux จากมือถือ พร้อมเสียง
> • ให้คอมหรือเครื่องอื่นของคุณดูเครื่องนี้ และคุมได้ด้วยแอปฟรี Shizuku
> • ส่งไฟล์ และคัดลอกข้อความหรือรูปจากเครื่องหนึ่งไปวางอีกเครื่อง
> • อ่านและตอบการแจ้งเตือนของมือถือบนคอม
> • SSH, SFTP และเทอร์มินัลภาษาไทยที่ต่อกลับเองเมื่อเน็ตหลุด
>
> คุณเลือกเองว่าเครื่องไหนทำอะไรได้ ทุกสิทธิ์ปิดไว้จนกว่าจะเปิด ต้องลง Zero Link บนอีกเครื่องด้วย โหลดได้ที่ zerolink.yumistack.net/th

## 9. ปล่อย

1. **Test and release > Testing > Internal testing** สร้างรุ่น อัปโหลด `.aab` แล้วลงจากลิงก์ที่ได้เพื่อลองจริงก่อน
2. บัญชีบุคคลที่สร้างหลัง 13 พฤศจิกายน 2023 ต้องทำ closed testing ให้มีผู้ทดสอบอย่างน้อย 12 คนติดต่อกัน 14 วันก่อน ถึงจะขอขึ้น production ได้
3. จากนั้นสร้างรุ่นใน **Production**

รุ่นต่อไปแค่อัปโหลด `.aab` ใหม่จากหน้า Actions เลขเวอร์ชันเพิ่มเองทุกครั้ง

## หลังขึ้น Play แล้ว

ใส่ลิงก์ `https://play.google.com/store/apps/details?id=net.yumistack.zerolink` ในหน้าเว็บ (`docs/index.html`) ได้ ตอนนี้ยังไม่ใส่เพราะหน้านั้นยังไม่มี

## สิ่งที่ต้องดูต่อ

- 31 สิงหาคม 2027 เป็นต้นไป Google น่าจะบังคับ target API 37 เหมือนที่ขยับทุกปี ตอนนั้นแอปต้องขอสิทธิ์ `ACCESS_LOCAL_NETWORK` และแจ้งเหตุผลใน Play Console ด้วย ไม่อย่างนั้นจะต่อกับเครื่องอื่นใน LAN ไม่ได้
- 15 กุมภาพันธ์ 2027 Google เริ่มเข้มเรื่องแรมและขนาดโค้ด ดูที่หน้า **Android vitals**
- ไฟล์ `.aab` มี arm64 และ x86_64 มือถือ 32 บิตจะไม่เห็นแอปใน Play เหมือนที่ไฟล์ `.apk` ลงไม่ได้
