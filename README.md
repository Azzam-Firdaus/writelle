# Writtle

Platform bercerita anonim & pseudonim berbasis Flutter, dengan Supabase sebagai backend.
Fokusnya tulisan panjang, suasana baca seperti buku, dan identitas penulis yang terlindungi.

- **Platform:** Flutter (target utama Android, plus iOS/Web/Desktop)
- **Versi:** `1.0.4+5`
- **Backend:** Supabase (Postgres + Auth + Storage + Realtime)
- **State management:** Riverpod

## Struktur proyek

```
lib/
├── core/           konstanta, tema, widget bersama, service, util
├── models/         model data
├── providers/      state Riverpod
├── repositories/   akses Supabase
└── screens/        layar per fitur

test/
├── unit/           unit test
├── widget/         widget test
└── widget_test.dart

tool/               script bantu (bukan bagian build aplikasi)
assets/images/      aset gambar (dideklarasi di pubspec.yaml)
supabase/           skema & migration database (lihat supabase/README.md)
docs/
├── design/         PRD, desain sistem, desain UI/UX
├── technical/      database & API, implementasi & pengujian
├── compliance/     Google Play, privasi, enforcement
└── archive/        dokumen/web lama
public/             halaman statis yang di-hosting (privacy policy, account deletion)
```

## Menjalankan

Prasyarat: Flutter SDK dengan Dart `^3.13.5`.

```bash
flutter pub get
flutter run
```

Konfigurasi Supabase ada di `lib/core/constants/supabase_constants.dart`
(URL project + publishable key). **Jangan pernah** menaruh `service_role` key di file itu.

## Pengujian & analisis

```bash
flutter analyze
flutter test
```

## Database

Sumber kebenaran skema ada di `supabase/migrations/`. `supabase/schema.sql` hanya
snapshot dan bisa tertinggal. Detail alur kerja, cara regenerate snapshot, dan aturan
arsip ada di [`supabase/README.md`](supabase/README.md).

## Script bantu

| Script | Fungsi |
|---|---|
| `tool/generate_writtle_reports.ps1` | Generate laporan/dokumen dari skema |
| `tool/generate_feature_graphic.dart` | Generate feature graphic dari aset |

## Dokumen

| Topik | Lokasi |
|---|---|
| Product requirements | `docs/design/PRD.md` |
| Desain sistem & bisnis | `docs/design/BUSINESS_AND_SYSTEM_DESIGN.md` |
| Desain UI/UX | `docs/design/UI_UX_DESIGN.md` |
| Database & API | `docs/technical/DATABASE_AND_API.md` |
| Implementasi & pengujian | `docs/technical/IMPLEMENTATION_AND_TESTING.md` |
| Google Play | `docs/compliance/GOOGLE_PLAY_RELEASE_CHECKLIST.md` |
| Privasi | `docs/compliance/PRIVACY_POLICY.md` |

## Catatan kontribusi

- Jangan commit `build/`, `.dart_tool/`, `android/key.properties`, atau file keystore.
- Config tooling lokal (`.agents/mcp.json`, `.codex/`, `.impeccable/`) sudah di-ignore.
- Perubahan skema database harus lewat file baru di `supabase/migrations/`.
