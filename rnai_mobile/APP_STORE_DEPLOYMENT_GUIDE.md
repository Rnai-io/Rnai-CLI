# 📱 คู่มือการนำแอป Rnai Scholar ขึ้น App Store และ Google Play Store

เอกสารสรุปขั้นตอนและคำสั่งสำหรับการสร้างไฟล์ติดตั้ง (Build Release) และนำแอปพลิเคชัน **Rnai Scholar** ขึ้นเผยแพร่บน **Apple App Store (iOS)** และ **Google Play Store (Android)**

---

## 1. ข้อมูลสำคัญของแอปพลิเคชัน (App Metadata)

| ข้อมูล | รายละเอียด |
| :--- | :--- |
| **ชื่อแอปภาษาไทย** | Rnai Scholar (สืบค้นวิจัย มสธ.) |
| **ชื่อแอปภาษาอังกฤษ** | Rnai Scholar |
| **Bundle ID / Application ID** | `th.ac.stou.rnai.scholar` |
| **Version / Build Number** | `1.0.0` (Build `1`) |
| **หมวดหมู่ (Category)** | การศึกษา (Education) / หนังสือและข้อมูลอ้างอิง (Books & Reference) |
| **จุดเด่นสำคัญ** | • บรรจุคลังงานวิจัย มสธ. พ.ศ. 2555–2569 ครบทั้ง **2,705 ระเบียน** ในตัวแอป (ค้นหาออฟไลน์ได้โดยไม่ต้องต่อเน็ต)<br>• ค้นหาตามอาจารย์ที่ปรึกษาได้ทันที (เช่น ดร.ศันสนีย์ สังสรรค์อนันต์ ครบ 90 เรื่อง)<br>• บรรจุคู่มือระเบียบสำนักบัณฑิตศึกษา (OGS) 69 หัวข้อ<br>• มีระบบ AI Assistant สรุปบทคัดย่อและตอบข้อสงสัย |

---

## 2. ขั้นตอนการขึ้น Google Play Store (Android)

Google Play Store บังคับให้ส่งไฟล์ในรูปแบบ **Android App Bundle (.aab)**

### ขั้นตอนที่ 2.1: สร้าง Keystore สำหรับลงนามแอป (Signing Key)
รันคำสั่งใน Terminal เพื่อสร้าง Keystore:
```bash
keytool -genkey -v -keystore ~/rnai-release-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias rnai-key
```

### ขั้นตอนที่ 2.2: กำหนดค่า key.properties
สร้างไฟล์ `rnai_mobile/android/key.properties`:
```properties
storePassword=รหัสผ่านที่ตั้งไว้
keyPassword=รหัสผ่านที่ตั้งไว้
keyAlias=rnai-key
storeFile=/Users/ชื่อผู้ใช้/rnai-release-key.jks
```

### ขั้นตอนที่ 2.3: สั่งคอมไพล์ Android App Bundle (.aab)
```bash
cd rnai_mobile
flutter build appbundle --release
```
*ไฟล์ผลลัพธ์จะอยู่ที่:* `rnai_mobile/build/app/outputs/bundle/release/app-release.aab`

### ขั้นตอนที่ 2.4: อัปโหลดขึ้น Google Play Console
1. เข้าไปที่ [Google Play Console](https://play.google.com/console)
2. สร้างแอปใหม่ ระบุชื่อ `Rnai Scholar` และภาษาเริ่มต้นเป็นภาษาไทย
3. ไปที่เมนู **Production** (หรือ **Internal Testing**) แล้วอัปโหลดไฟล์ `app-release.aab`
4. กรอกแบบสอบถาม **Content Rating** (เรตติ้งทั่วไป 3+) และ **Data Safety** (ระบุว่าไม่มีการเก็บข้อมูลส่วนบุคคลระบุตัวตนของผู้ใช้)

---

## 3. ขั้นตอนการขึ้น Apple App Store (iOS)

Apple กำหนดให้ลงนามและส่งผ่าน **Xcode** หรือ **Transporter**

### ขั้นตอนที่ 3.1: เปิดโปรเจกต์ใน Xcode
```bash
cd rnai_mobile
open ios/Runner.xcworkspace
```

### ขั้นตอนที่ 3.2: ตรวจสอบ Signing & Capabilities
1. ใน Xcode เลือกแถบ **Runner** (ซ้ายบน) -> ไปที่แท็บ **Signing & Capabilities**
2. ในส่วน **Team** ให้เลือกบัญชี Apple Developer Program ของท่าน
3. ตรวจสอบ Bundle Identifier ให้ตรงกับ: `th.ac.stou.rnai.scholar`

### ขั้นตอนที่ 3.3: คอมไพล์ไฟล์ iOS Archive / IPA
สามารถรันผ่านคำสั่ง CLI ได้ทันที:
```bash
cd rnai_mobile
flutter build ipa --release
```
*หรือทำผ่าน Xcode:*  
เลือก Product -> **Archive** -> เมื่อเสร็จแล้วหน้าต่าง Organizer จะเปิดขึ้นมา -> กด **Distribute App** -> เลือก **App Store Connect** -> **Upload**

### ขั้นตอนที่ 3.4: ข้อกำหนดในการผ่านการตรวจของ Apple (App Store Review)
- **Guideline 4.2 (Minimum Functionality):** แอป Rnai Scholar ผ่านเกณฑ์นี้อย่างสมบูรณ์ เพราะมีคลังข้อมูลระเบียนวิจัย 2,705 เรื่อง และคู่มือ OGS 69 เรื่อง บรรจุอยู่ในตัวแอปแบบ Offline First ผู้ตรวจสามารถเปิดค้นหา กรองข้อมูล และอ่านบทคัดย่อได้ทันทีโดยไม่จำเป็นต้องล็อกอินหรือเปิดเซิร์ฟเวอร์
- **App Privacy:** ระบุใน App Store Connect ว่า **Data Not Collected** (ไม่มีการเก็บข้อมูลส่วนบุคคล)

---

## 4. โครงสร้างซอร์สโค้ดของแอปโมบาย

```
rnai_mobile/
├── assets/
│   └── data/
│       ├── scholar_archive.json   (คลังระเบียน 2,705 รายการ)
│       └── ogs_knowledge.json     (คู่มือระเบียบ OGS 69 หัวข้อ)
├── lib/
│   ├── main.dart                  (จุดเริ่มต้นของแอป)
│   ├── models/
│   │   ├── scholar_record.dart    (โมเดลระเบียนงานวิจัย + แขนงวิชา + ที่ปรึกษา)
│   │   └── guide_doc.dart         (โมเดลคู่มือระเบียบ OGS)
│   ├── services/
│   │   ├── api_service.dart       (เชื่อมต่อ REST API สื่อสารกับ AI Server)
│   │   ├── archive_service.dart   (ระบบค้นหาออฟไลน์ความเร็วสูง)
│   │   └── guide_service.dart     (ระบบค้นหาคู่มือ OGS ออฟไลน์)
│   ├── screens/
│   │   ├── main_shell.dart        (โครงสร้างหลัก 3 แท็บ + แถบสถานะ Server)
│   │   ├── chat_screen.dart       (หน้าห้องแชทสืบค้น AI)
│   │   ├── catalog_screen.dart    (หน้าทำเนียบงานวิจัย การ์ด/ตาราง)
│   │   └── guide_screen.dart      (หน้าคู่มือระเบียบ OGS)
│   └── widgets/
│       └── settings_dialog.dart   (หน้าต่างตั้งค่า Server URL และเกี่ยวกับแอป)
```
