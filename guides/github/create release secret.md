
---
title: Panduan Kredensial & GitHub Secrets (Internet Archive & SourceForge)
tags:
  - github-actions
  - internet-archive
  - sourceforge
  - cicd
  - secrets
created: 2026-12-17
---

# Panduan Kredensial & GitHub Secrets (Internet Archive & SourceForge)

> [!info] Konteks Alur Kerja
> Workflow berjalan di repositori **host** (Organisasi B) melalui event `repository_dispatch` (`distro-release-updater`) dan memanggil fungsi `verpack_release_repository_push` di `release/scripts/pack.sh`. Secrets yang digunakan (`INAR_ACCK`, `INAR_SECK`, `SOFR_USER`, `SOFR_PATH`, `SOFR_KEYS`) harus tersedia di konteks repositori **host** (bukan diambil otomatis lintas organisasi dari repositori *node* di Organisasi A).

---

## 1. Menyiapkan Kredensial Internet Archive (`INAR_ACCK` & `INAR_SECK`)

Fungsi `verpack_release_repository_push` menggunakan `ia configure` dan `ia upload` untuk mengunggah folder hasil build ISO ke item `${slug_tag}` (`radova-iso-<profil>`).

1. Login ke akun **Internet Archive** melalui browser di `https://archive.org`.
2. Buka halaman kunci S3/API akun Anda di `https://archive.org/account/s3.php`.
3. Jika kunci belum dibuat, klik tombol untuk menghasilkan atau mengaktifkan kunci S3 API.
4. Catat dua nilai kunci yang muncul:
   - **S3 Access Key** $\rightarrow$ nilai untuk secret `INAR_ACCK`
   - **S3 Secret Key** $\rightarrow$ nilai untuk secret `INAR_SECK`
5. Pastikan runner memiliki `ia` CLI terpasang (upload hanya dijalankan jika perintah `ia` tersedia serta `inar_acc` dan `inar_sec` tidak kosong).

> [!tip] Pemasangan `ia` CLI di Runner
> Jika runner `ubuntu-latest` belum memiliki perintah `ia`, tambahkan langkah instalasi `ia` CLI (misalnya `pip install internetarchive`) di workflow sebelum step `2.5`.

---

## 2. Menyiapkan Akun, Path, dan SSH Key SourceForge (`SOFR_USER`, `SOFR_PATH`, `SOFR_KEYS`)

Upload ke SourceForge memakai `rsync` melalui SSH ke host `frs.sourceforge.net` dengan opsi `BatchMode=yes`, sehingga membutuhkan pasangan SSH key tanpa prompt interaktif.

1. **Siapkan Username (`SOFR_USER`)**
   - Gunakan username akun SourceForge Anda yang memiliki hak akses tulis pada proyek tujuan.
   - Simpan nilai ini sebagai secret `SOFR_USER`.

2. **Tentukan Path FRS (`SOFR_PATH`)**
   - Gunakan jalur File Release System (FRS) di `frs.sourceforge.net`, umumnya di bawah `/home/frs/project/<PROJECTNAME>/...` (ganti `<PROJECTNAME>` dengan nama proyek pada URL proyek SourceForge Anda).
   - Pastikan direktori tujuan tersedia atau dapat ditulis oleh akun Anda, lalu simpan nilai path tersebut sebagai secret `SOFR_PATH`.

3. **Buat SSH Key Pair Tanpa Passphrase**
   - Jalankan perintah berikut di terminal lokal:

     ```bash
     ssh-keygen -t ed25519 -C "ci-sourceforge-release" -f ./sf_release_key -N ""
     ```

   - Perintah ini menghasilkan dua file:
     - `sf_release_key` (**private key**) $\rightarrow$ simpan ke GitHub Secret `SOFR_KEYS`.
     - `sf_release_key.pub` (**public key**) $\rightarrow$ daftarkan ke akun SourceForge.

4. **Daftarkan Public Key (`sf_release_key.pub`) ke SourceForge**
   - Login ke akun SourceForge Anda di browser.
   - Masuk ke pengaturan akun bagian **SSH Keys**.
   - Salin seluruh isi file `sf_release_key.pub` (`ssh-ed25519 ...`) dan simpan di pengaturan SSH Keys SourceForge.

> [!warning] Keamanan Private Key
> Jangan pernah mengunggah atau men-commit file `sf_release_key` ke repositori Git. Saat runtime, `verpack_release_repository_push` menulis key ke file sementara (`$HOME/.ssh/id_ed25519_sf`) dengan izin `600` dan membersihkannya lewat `trap` saat fungsi selesai.

---

## 3. Menambahkan Secrets ke GitHub Actions

Tambahkan secrets pada repositori **host** tempat workflow berjalan (atau di Organization Secret organisasi *host* yang diizinkan untuk repositori *host*):

1. Buka repositori **host** di GitHub.
2. Klik tab **Settings**.
3. Pada menu sebelah kiri, pilih **Secrets and variables** $\rightarrow$ **Actions**.
4. Klik tombol **New repository secret**.
5. Buat kelima secret berikut dengan nama yang sama persis:

| Secret Name | Sumber Nilai                               | Variabel `env:` di Step `2.5` |
| :---------- | :----------------------------------------- | :---------------------------- |
| `INAR_ACCK` | Internet Archive S3 Access Key             | `inar_acc`                    |
| `INAR_SECK` | Internet Archive S3 Secret Key             | `inar_sec`                    |
| `SOFR_USER` | Username akun SourceForge                  | `sofr_usr`                    |
| `SOFR_PATH` | Path tujuan FRS (`frs.sourceforge.net`)    | `sofr_pth`                    |
| `SOFR_KEYS` | Isi lengkap private key (`sf_release_key`) | `sofr_key`                    |

6. Klik **Add secret** untuk menyimpan masing-masing secret.

---

## 4. Checklist Verifikasi Sebelum Uji Coba

- [ ] Nama secret di GitHub Actions sama persis dengan `INAR_ACCK`, `INAR_SECK`, `SOFR_USER`, `SOFR_PATH`, dan `SOFR_KEYS`.
- [ ] Isi `SOFR_KEYS` disalin lengkap dari baris `-----BEGIN OPENSSH PRIVATE KEY-----` hingga `-----END OPENSSH PRIVATE KEY-----` tanpa terpotong.
- [ ] Public key (`sf_release_key.pub`) sudah tersimpan pada pengaturan SSH Keys akun SourceForge.
- [ ] File lokal `sf_release_key` dan `sf_release_key.pub` sudah dihapus dari mesin lokal setelah selesai dikonfigurasi.