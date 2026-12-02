# Arsip SQL Supabase

Folder ini berisi script SQL lama yang **logikanya sudah ada** di sumber yang lebih baru.
File dipindah, bukan dihapus, supaya riwayat dan isinya tetap bisa dibuka kalau ada
insiden produksi yang perlu ditelusuri. **Jangan jalankan file di folder ini** kecuali
kamu memang sedang memulihkan database lama.

Sumber kebenaran saat ini adalah `supabase/migrations/` dan `supabase/schema.sql`.

| File diarsipkan | Alasan | Pengganti |
|---|---|---|
| `enable_realtime.sql` | Realtime publication sudah ada di `schema.sql` bagian 6 | `schema.sql` |
| `enable_scribes_and_admin_realtime.sql` | Sama, hanya DO block idempoten | `schema.sql` bagian 6 |
| `fix_cover_storage.sql` | Kolom `cover_url`, bucket storage, dan `public_stories_view` sudah ada di schema | `schema.sql` |
| `admin_only_anonymous_story_identity.sql` | RLS anonim + view privasi sudah ada di schema | `schema.sql` |
| `fix_follows_and_offline_sync.sql` | GRANT + RLS `follows` sudah ada di schema | `schema.sql` |
| `harden_rls_policies.sql` | Policy `profiles`/`categories` yang hardened sudah ada di schema | `schema.sql` |
| `security_hardening.sql` | 12 objek (trigger, policy, revoke) semuanya ada di schema | `schema.sql` |
| `user_notifications.sql` | Tabel + RPC notifikasi sudah ada di schema | `schema.sql` |
| `fix_comment_report_and_delete.sql` | Digantikan rangkaian migration `story_comments` | `migrations/20261201_*` s/d `20261205_*` |

## Yang sengaja TIDAK diarsipkan

| File | Alasan tetap di `supabase/` |
|---|---|
| `schema.sql` | Snapshot skema, dipakai `tool/generate_writtle_reports.ps1` |
| `retention_and_reports_fix.sql` | Disebut 4x di `GOOGLE_PLAY_RELEASE_CHECKLIST.md` |
| `fix_audit_logs_realtime.sql` | Disebut di checklist |
| `fix_categories_permissions.sql` | Disebut di checklist |
| `fix_trash_retention_and_permanent_delete.sql` | Disebut di checklist |
| `harden_purge_rpc_admin_only.sql` | Disebut 3x di checklist |
| `optimize_database_integrity_and_performance.sql` | Disebut di checklist |
| `dedupe_notification_delivery.sql` | Perbaikan data satu kali — bukti sudah/belum dijalankan |
| `backfill_placeholder_pen_names.sql` | Backfill data satu kali, bukan DDL |
