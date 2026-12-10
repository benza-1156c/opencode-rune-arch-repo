# OpenCode Rune — personal Arch repository

Repository นี้สร้าง pacman repository สำหรับ **x86_64** โดยใช้เฉพาะไฟล์จาก
[`anomalyco/opencode-rune/releases/latest`](https://github.com/anomalyco/opencode-rune/releases/latest)
ไม่ได้ดึง commit จาก branch `dev` และไม่ต้องรอ AUR อัปเดต PKGBUILD

GitHub Actions จะ:

1. ตรวจ GitHub release ล่าสุดทุกชั่วโมง
2. เลือก `OpenCode-Rune-<version>-linux-x64.AppImage`
3. ใช้ SHA-256 จาก GitHub API ตรวจสอบไฟล์ผ่าน `makepkg`
4. สร้างและเซ็น `opencode-rune-bin-<version>.pkg.tar.zst`
5. สร้างและเซ็นฐานข้อมูล `opencode-rune.db`
6. เผยแพร่ผ่าน GitHub Pages แบบ atomic deployment
7. ข้ามการดาวน์โหลดและ deploy ถ้าเวอร์ชันยังไม่เปลี่ยน

## ไฟล์สำคัญ

- `PKGBUILD.template` — แม่แบบแพ็กเกจ Arch
- `scripts/update-repo.sh` — ค้นหา release, สร้างแพ็กเกจ และสร้าง pacman database
- `.github/workflows/update-repository.yml` — ตารางอัปเดตและ deployment

## 1. สร้าง GitHub repository

สร้าง **public repository** เปล่าชื่อ `opencode-rune-arch-repo` โฟลเดอร์นี้ถูก
initialize เป็น Git repo และ commit ไว้ให้แล้ว จึงเหลือเพียงเพิ่ม remote และ push:

```bash
cd /home/benza/Documents/opencode-rune-arch-repo
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/opencode-rune-arch-repo.git
git push -u origin main
```

จากนั้นไปที่ **Settings → Pages → Build and deployment** แล้วเลือก
**Source: GitHub Actions**

> GitHub Pages ในโครงสร้างนี้เหมาะกับ repository ส่วนตัวหรือผู้ใช้จำนวนไม่มาก
> ไม่เหมาะกับมิเรอร์สาธารณะที่มีปริมาณดาวน์โหลดสูง

## 2. สร้างคีย์เซ็น repository

สร้างคีย์เฉพาะสำหรับ repository นี้ ไม่ควรใช้คีย์ส่วนตัวที่ใช้งานอยู่ทุกวัน:

```bash
gpg --batch --pinentry-mode loopback --passphrase '' \
  --quick-generate-key \
  'OpenCode Rune Arch Repo <YOUR_EMAIL>' ed25519 sign never
```

อ่าน fingerprint และ export private key:

```bash
REPO_KEY_UID='OpenCode Rune Arch Repo <YOUR_EMAIL>'
FINGERPRINT="$(
  gpg --list-secret-keys --with-colons "$REPO_KEY_UID" \
    | awk -F: '$1 == "fpr" { print $10; exit }'
)"
printf 'Fingerprint: %s\n' "$FINGERPRINT"
gpg --batch --pinentry-mode loopback --passphrase '' \
  --armor --export-secret-keys "$FINGERPRINT"
```

คัดลอก private key ทั้งก้อน ตั้งแต่ `-----BEGIN PGP PRIVATE KEY BLOCK-----`
จนถึง `-----END PGP PRIVATE KEY BLOCK-----` แล้วเพิ่มใน GitHub ที่
**Settings → Secrets and variables → Actions → New repository secret**

```text
Name: ARCH_REPO_GPG_PRIVATE_KEY
Secret: <private key ที่ export ได้>
```

อย่า commit หรือส่ง private key นี้ให้ผู้อื่น คีย์ไม่มี passphrase เพื่อให้ CI
เซ็นอัตโนมัติได้ จึงต้องเก็บไว้เฉพาะใน GitHub Actions secret และควรสร้างคีย์ใหม่
ถ้าคีย์หลุด

## 3. สร้าง repository ครั้งแรก

เปิดแท็บ **Actions → Update OpenCode Rune repository → Run workflow**

การรันแบบ manual จะบังคับสร้างใหม่ ส่วนการรันตามเวลาจะข้ามเมื่อ release ไม่เปลี่ยน
หลัง workflow สำเร็จ repository จะอยู่ที่:

```text
https://YOUR_GITHUB_USERNAME.github.io/opencode-rune-arch-repo/
```

GitHub อาจหยุด scheduled workflows ของ public repository ที่ไม่มีกิจกรรมเป็นเวลานาน
หากเกิดเหตุการณ์นั้นให้เปิดหน้า Actions แล้วเปิด schedule อีกครั้ง

## 4. ตั้งค่าเครื่อง Arch/CachyOS

กำหนด URL ของเว็บ repository และอ่าน fingerprint:

```bash
REPO_URL='https://YOUR_GITHUB_USERNAME.github.io/opencode-rune-arch-repo'
FINGERPRINT="$(curl -fsSL "$REPO_URL/FINGERPRINT")"
printf 'Repository key: %s\n' "$FINGERPRINT"
```

ตรวจ fingerprint ให้ตรงกับคีย์ที่สร้างไว้ แล้วเพิ่มและเชื่อถือคีย์ใน pacman:

```bash
curl -fsSL "$REPO_URL/opencode-rune-repo.asc" | sudo pacman-key --add
sudo pacman-key --lsign-key "$FINGERPRINT"
```

เพิ่มส่วนนี้ใน `/etc/pacman.conf`:

```ini
[opencode-rune]
SigLevel = Required
Server = https://YOUR_GITHUB_USERNAME.github.io/opencode-rune-arch-repo/$arch
```

จากนั้นอัปเดตระบบและแพ็กเกจพร้อมกัน:

```bash
sudo pacman -Syu opencode-rune-bin
opencode-rune --version
```

แพ็กเกจใน repo ใช้ชื่อ `opencode-rune-bin` เหมือน AUR จึงสามารถอัปเดตทับ
แพ็กเกจเดิมได้โดยไม่ต้องลง `opencode-rune-git` เพิ่ม

> Repository จะเตรียมเวอร์ชันล่าสุดไว้ให้เท่านั้น เครื่องยังต้องรัน `pacman -Syu`
> หรือ `paru -Syu` เพื่ออัปเดต ไม่ได้ตั้ง background auto-upgrade ให้โดยอัตโนมัติ

## ตรวจสอบ release โดยไม่ดาวน์โหลด AppImage

ใช้ได้บน Arch ที่มี `curl`, `jq` และ `makepkg`:

```bash
RESOLVE_ONLY=1 scripts/update-repo.sh
makepkg --printsrcinfo --dir .build
```

คำสั่งนี้เขียนไฟล์ลง `.build/` เท่านั้น ไม่สร้างหรือติดตั้งแพ็กเกจ
