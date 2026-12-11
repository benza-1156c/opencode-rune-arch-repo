# OpenCode Rune — personal Arch repository

pacman repository ส่วนตัวที่สร้างแพ็กเกจจาก **Latest Release บน GitHub**
ของ [`anomalyco/opencode-rune`](https://github.com/anomalyco/opencode-rune)
โดยตรง ไม่ต้องรอ AUR อัปเดต PKGBUILD และไม่ดึงโค้ดจาก branch `dev`

- Source repo: https://github.com/benza-1156c/opencode-rune-arch-repo
- Online pacman repo: https://benza-1156c.github.io/opencode-rune-arch-repo/
- สถาปัตยกรรม: `x86_64`
- ชื่อแพ็กเกจ: `opencode-rune-bin` (ชื่อเดียวกับ AUR จึงอัปเกรดทับได้เลย)
- Signing key fingerprint: `41043E88517E0BCD35A1393F40422A17F2A6BBF7`

## สถานะเครื่องนี้

ติดตั้งจาก repository นี้แล้ว ตรวจสอบด้วย:

```bash
pacman -Q opencode-rune-bin
pacman -Qi opencode-rune-bin | grep 'Installed From'
opencode-rune --version
```

`Installed From` ต้องแสดง `opencode-rune` และ repo นี้ถูกใส่ไว้ก่อน repo อื่น
ใน `/etc/pacman.conf` ส่วน backup ก่อนติดตั้งอยู่ที่
`/etc/pacman.conf.bak-opencode-rune-*`

## ระบบทำงานยังไง

1. GitHub Actions เช็ก Latest Release ทุกชั่วโมง
2. เลือกไฟล์ `OpenCode-Rune-<version>-linux-x64.AppImage`
3. ตรวจ SHA-256 จาก GitHub API ผ่าน `makepkg`
4. สร้างและเซ็นแพ็กเกจ `.pkg.tar.zst`
5. สร้างและเซ็นฐานข้อมูล `opencode-rune.db`
6. เผยแพร่ผ่าน GitHub Pages
7. ข้ามทุกขั้นตอนถ้าเวอร์ชันยังไม่เปลี่ยน

เครื่อง Arch ยังต้องรันคำสั่งอัปเดตเองเมื่อต้องการเวอร์ชันใหม่:

```bash
sudo pacman -Syu
# หรือ
paru -Syu
```

## ข้อมูลผู้ใช้ไม่หาย

แพ็กเกจแตะเฉพาะไฟล์โปรแกรมใน `/usr` เท่านั้น ข้อมูลจะไม่ถูกลบหรือเขียนทับ:

- Config: `~/.config/opencode`
- ข้อมูล/แชต/ฐานข้อมูล: `~/.local/share/opencode`
- State: `~/.local/state/opencode`

หลังอัปเกรด ควรรีสตาร์ต OpenCode Rune หนึ่งครั้งเพื่อให้โหลดไบนารีเวอร์ชันใหม่

## ตรวจ repo และเวอร์ชันล่าสุด

```bash
curl -fsSL https://benza-1156c.github.io/opencode-rune-arch-repo/latest.json
```

## ถ้าต้องการถอด repo นี้ออก

ลบ 3 บรรทัดของ `[opencode-rune]` ใน `/etc/pacman.conf`
หรือกู้คืนจากไฟล์ backup แล้วติดตั้งจาก AUR แทน:

```bash
paru -S opencode-rune-bin
```

คำสั่ง `sudo pacman -R opencode-rune-bin` จะลบเฉพาะไฟล์โปรแกรม
ข้อมูลใน `~/.config/opencode` และ `~/.local/share/opencode` ยังคงอยู่

## โครงสร้างโปรเจกต์

- `PKGBUILD.template` — แม่แบบแพ็กเกจ Arch
- `scripts/update-repo.sh` — หา release ล่าสุด, สร้างแพ็กเกจ, เซ็นและ publish repo
- `scripts/install-on-this-machine.sh` — ติดตั้ง repo นี้ลงเครื่อง Arch ให้เป็นแพ็กเกจหลัก
- `.github/workflows/update-repository.yml` — ตารางอัปเดตและ deploy ไป GitHub Pages

## หมายเหตุความปลอดภัย

Private signing key เก็บเป็น GitHub Actions secret ชื่อ
`ARCH_REPO_GPG_PRIVATE_KEY` และอยู่ใน GPG keyring ของเครื่องเจ้าของ repo
เท่านั้น ห้ามนำไปแชร์ ถ้าคีย์หลุด ให้สร้างคีย์ใหม่ เปลี่ยน secret แล้วให้เครื่อง
ลูกข่ายเพิ่ม public key ใหม่ด้วย `pacman-key`
