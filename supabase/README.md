# Supabase — struktur dan sumber kebenaran

## Sumber kebenaran

| Peran | Lokasi |
|---|---|
| **Sumber kebenaran** perubahan skema | `supabase/migrations/` |
| Snapshot skema (untuk dibaca & dilaporkan) | `supabase/schema.sql` |
| Script operasional / one-off yang masih relevan | `supabase/*.sql` |
| Script lama yang sudah digantikan | `supabase/archive/` |

`schema.sql` **bukan** sumber kebenaran. File itu snapshot dan bisa tertinggal dari
migration terbaru.

## Status saat ini

- `supabase/config.toml` **belum ada** → Supabase CLI belum ter-link ke project.
- Migration `20261201_*` s/d `20261205_*` menambahkan fitur `story_comments`
  yang belum sepenuhnya ikut ke `schema.sql`.
- Migration terakhir: `20261211_storage_admin_cleanup.sql`.

## Regenerate snapshot `schema.sql`

Prasyarat: Supabase CLI terpasang dan sudah login.

```bash
supabase init                 # sekali saja, membuat config.toml
supabase link --project-ref <project-ref>
supabase db dump --schema public,private > supabase/schema.sql
```

Catatan: `db dump` butuh koneksi ke database live. Jalankan hanya saat kamu punya
akses ke project Supabase yang benar, lalu review diff `schema.sql` sebelum commit.

## Menambah perubahan skema baru

1. Buat file di `supabase/migrations/` dengan nama `YYYYMMDD_deskripsi_singkat.sql`
2. Tulis SQL yang idempoten (`IF NOT EXISTS`, `CREATE OR REPLACE`, `DROP ... IF EXISTS`)
3. Jalankan di Supabase SQL Editor atau lewat `supabase db push`
4. Regenerate `schema.sql` (langkah di atas)
5. Kalau script baru masih dibutuhkan untuk deployment manual, update
   `GOOGLE_PLAY_RELEASE_CHECKLIST.md` agar urutannya tetap benar

## Aturan arsip

File di `supabase/archive/` hanya untuk penelusuran riwayat. Isinya sudah tercakup
di `schema.sql` atau `migrations/`. Detail per file ada di
[`archive/README.md`](archive/README.md). Jangan hapus file arsip selama masih ada
kemungkinan rollback database.
