# HOSPITAL WATER MANAGEMENT SYSTEM
**ระบบบริหารจัดการน้ำประปาในโรงพยาบาล**

เว็บแอพพลิเคชันแบบ **Single Page Application (SPA)** ไฟล์หลักเพียงไฟล์เดียว (`index.html`) พัฒนาด้วย HTML5, CSS3, JavaScript ES6+ และเชื่อมต่อฐานข้อมูลจริงผ่าน **Supabase (PostgreSQL + Authentication + Storage + Row Level Security)** พร้อมเผยแพร่ผ่าน **GitHub Pages** ได้ทันทีโดยไม่ใช้ React, Vue, Angular หรือ Node.js และไม่ใช้ Mock Data

---

## โครงสร้างไฟล์ในโปรเจกต์

| ไฟล์ | หน้าที่ |
| :--- | :--- |
| `index.html` | ไฟล์เว็บแอพพลิเคชันหลักเพียงไฟล์เดียว (รวม HTML, CSS และ JavaScript ทั้งหมด) |
| `supabase/01_schema_and_rls.sql` | สคริปต์สร้างตารางฐานข้อมูล, Triggers, Audit Logs อัตโนมัติ, Dynamic Schema, Storage Bucket และนโยบาย Row Level Security (RLS) |
| `supabase/02_bootstrap_super_admin.sql` | สคริปต์ Admin Bootstrap ที่ปลอดภัยสำหรับกำหนดสิทธิ์บัญชี Super Admin เพียง 1 บัญชี (`Sangtawan`) โดยไม่มีรหัสผ่านในโค้ด |
| `README.md` | คู่มือการติดตั้งและเผยแพร่ระบบ |

---

## โมดูลและความสามารถหลัก

1. **ระบบสมัครสมาชิก เข้าสู่ระบบ และลืมรหัสผ่าน (Supabase Auth)**
   - เข้าสู่ระบบได้ทั้งด้วย **Username** หรือ **Email** พร้อมปุ่มแสดง/ซ่อนรหัสผ่าน
   - สมัครสมาชิกพร้อมตรวจสอบ Username/Email ซ้ำ และตรวจสอบความแข็งแรงของรหัสผ่าน (ไม่เก็บรหัสผ่านเป็นข้อความธรรมดา)
   - บัญชีใหม่จะมีสถานะ `Pending` โดยอัตโนมัติที่ระดับฐานข้อมูล ต้องรอ Admin/Super Admin อนุมัติก่อนเข้าใช้งาน
   - รองรับการรีเซ็ตรหัสผ่านทางอีเมล (Supabase Password Recovery) และตั้งรหัสผ่านใหม่ผ่าน Redirect URL ของ GitHub Pages
2. **ระบบกำหนดสิทธิ์ผู้ใช้งาน 4 ระดับ (บังคับใช้ระดับ PostgreSQL RLS + Triggers)**
   - **Super Admin (`Sangtawan`)**: มีได้สูงสุดเพียง 1 บัญชีในระบบ ควบคุมทุกโมดูล จัดการ Admin/Staff/Viewer ตั้งค่าระบบ เพิ่มเมนูใหม่ เพิ่มตารางใหม่ เพิ่มฟิลด์ใหม่ ดู Audit Logs กู้คืน/ลบถาวร และสำรองข้อมูลทั้งระบบ
   - **Admin**: อนุมัติสมาชิก จัดการ Staff/Viewer เพิ่ม/แก้ไข/ย้ายไปถังขยะ/กู้คืนข้อมูลปฏิบัติการ และดู Audit Logs (ไม่สามารถเลื่อนสิทธิ์ตนเองหรือผู้อื่นเป็น Super Admin ได้)
   - **Staff**: บันทึกข้อมูลปฏิบัติการทุกโมดูล แนบภาพหลักฐานผ่าน Supabase Storage แก้ไขรายการของตนเอง และดูรายงาน
   - **Viewer**: ดู Dashboard ค้นหา กรองข้อมูล และดู/พิมพ์/ส่งออกรายงาน (Read-Only)
3. **โมดูลปฏิบัติการหลักของโรงพยาบาล**
   - **แดชบอร์ดภาพรวม**: การ์ด KPI 4 สี, กราฟแนวโน้มใช้น้ำ (ลบ.ม.), กราฟใช้ไฟฟ้า (kWh), กราฟคลอรีนอิสระเทียบเกณฑ์มาตรฐาน และสัดส่วนผลตรวจคุณภาพน้ำ
   - **ระบบมิเตอร์น้ำ**: ดึงเลขมิเตอร์ครั้งก่อนอัตโนมัติตามรหัสมิเตอร์ คำนวณปริมาณใช้น้ำ (ลบ.ม.) และแนบภาพหน้าปัด
   - **ระบบมิเตอร์ไฟฟ้า**: ดึงเลขมิเตอร์ล่าสุดอัตโนมัติ คำนวณหน่วยไฟฟ้า (kWh) และค่าไฟประมาณการ (บาท)
   - **ระบบผสมคลอรีน**: คำนวณความเข้มข้นสารละลายคลอรีนอัตโนมัติ (`%` และ `ppm`)
   - **ระบบเติมคลอรีน**: คำนวณปริมาณสารละลายที่จ่ายจากระดับถังก่อน/หลัง และติดตามสถานะปั๊มโดสซิ่ง
   - **ระบบตรวจสอบคุณภาพน้ำ**: ประเมินผล `ผ่านเกณฑ์ / เฝ้าระวัง / ไม่ผ่านเกณฑ์` อัตโนมัติตามเกณฑ์ต้นทาง/ปลายทาง พร้อมบันทึกการแก้ไขและแจ้งเตือนบน Topbar
   - **ระบบรายงานผลการดำเนินงาน**: สรุป KPI รวมถึงค่าพลังงานจำเพาะ (`kWh/ลบ.ม.`), พิมพ์รายงาน/บันทึก PDF พร้อมช่องลงนาม และส่งออกไฟล์ CSV (รองรับภาษาไทยใน Excel)
4. **ระบบตรวจสอบและต่อยอดในอนาคต**
   - ตรวจสอบสถานะการเชื่อมต่อฐานข้อมูล Supabase แบบเรียลไทม์พร้อมค่า Latency (ms)
   - รองรับ **Dark Mode / Light Mode** และ **Responsive Design** (Desktop, Tablet, Mobile)
   - Super Admin สามารถเพิ่มฟิลด์ใหม่ในโมดูลเดิม เพิ่มตารางข้อมูลใหม่ เพิ่มเมนูใหม่ใน Sidebar และสำรองข้อมูลทั้งระบบเป็นไฟล์ `.json`

---

## ขั้นตอนการติดตั้งและเปิดใช้งานจริง

### ขั้นตอนที่ 1: สร้างโปรเจกต์ Supabase และรันฐานข้อมูล
1. เข้าไปที่ [Supabase Dashboard](https://supabase.com/dashboard) และสร้างโปรเจกต์ใหม่
2. เปิดเมนู **SQL Editor &rarr; New Query**
3. คัดลอกเนื้อหาทั้งหมดในไฟล์ `supabase/01_schema_and_rls.sql` มาวางแล้วกด **Run**
4. ตรวจสอบว่าตารางทั้งหมดและ Storage Bucket ชื่อ `water-attachments` ถูกสร้างสำเร็จ

### ขั้นตอนที่ 2: ตั้งค่า Authentication Redirect URL สำหรับ GitHub Pages
1. ไปที่ **Authentication &rarr; URL Configuration** ใน Supabase Dashboard
2. ตั้งค่า **Site URL** เป็น URL ของ GitHub Pages เช่น `https://<username>.github.io/<repo-name>/`
3. เพิ่ม URL เดียวกันลงใน **Redirect URLs** (เพื่อให้ลิงก์ยืนยันอีเมลและลิงก์รีเซ็ตรหัสผ่านกลับมาที่หน้าเว็บได้อย่างถูกต้อง)

### ขั้นตอนที่ 3: เชื่อมต่อ `index.html` เข้ากับ Supabase
เลือกวิธีใดวิธีหนึ่งต่อไปนี้:
- **วิธีที่ 1 (แนะนำสำหรับเผยแพร่ GitHub Pages ให้เจ้าหน้าที่ทุกคนใช้งานทันที):**
  เปิดไฟล์ `index.html` ค้นหา `SUPABASE_DEFAULT_CONFIG` แล้วใส่เฉพาะ `url` และ `anonKey` (จาก Supabase &rarr; Settings &rarr; API):
  ```js
  const SUPABASE_DEFAULT_CONFIG = {
    url: 'https://YOUR_PROJECT_REF.supabase.co',
    anonKey: 'YOUR_PUBLIC_ANON_KEY',
    bucket: 'water-attachments',
  };
  ```
  > **คำเตือนความปลอดภัย:** ห้ามใส่ `service_role` key หรือรหัสผ่านใดๆ ในไฟล์ `index.html` โดยเด็ดขาด
- **วิธีที่ 2 (ตั้งค่าผ่านหน้าเว็บ):**
  เปิด `index.html` แล้วคลิกปุ่มสถานะฐานข้อมูลด้านบนซ้ายเพื่อกรอก Project URL และ Anon Key (บันทึกไว้ในเบราว์เซอร์เครื่องนั้น)

### ขั้นตอนที่ 4: สร้างบัญชี Super Admin (`Sangtawan`) ด้วย Admin Bootstrap
1. สร้างบัญชีผู้ใช้งานสำหรับ `Sangtawan` ผ่านหน้า **สมัครสมาชิก** บนเว็บไซต์ (ใช้ Username = `Sangtawan`) หรือสร้างผ่าน **Supabase Dashboard &rarr; Authentication &rarr; Users &rarr; Add user**
2. เปิดไฟล์ `supabase/02_bootstrap_super_admin.sql` แก้ไขตัวแปร `v_target_email` เป็นอีเมลจริงของบัญชี `Sangtawan`
3. นำไปรันใน **Supabase SQL Editor** เพียงครั้งเดียว ระบบจะกำหนดสิทธิ์ `super_admin` และอนุมัติบัญชี `Sangtawan` ให้โดยอัตโนมัติ พร้อมบันทึก Audit Log

### ขั้นตอนที่ 5: เผยแพร่ขึ้น GitHub Pages
1. สร้าง Repository บน GitHub และอัปโหลดไฟล์ `index.html` (และโฟลเดอร์ `supabase/` + `README.md`)
2. ไปที่ **Settings &rarr; Pages &rarr; Build and deployment**
3. เลือก Source เป็น **Deploy from a branch** เลือก Branch `main` และโฟลเดอร์ `/ (root)` แล้วกด **Save**
4. เข้าใช้งานผ่านลิงก์ `https://<username>.github.io/<repo-name>/` ได้ทันที
