$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression

$outDir = Join-Path (Get-Location) 'docs\laporan_writtle_per_bab'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

function Xml([string]$s) { [System.Security.SecurityElement]::Escape($s) }
function P($d,[string]$text,[string]$style='Normal',[string]$align='both') { $d.items.Add([pscustomobject]@{kind='p';text=$text;style=$style;align=$align}) }
function Add-Heading($d,[string]$text) { P $d $text 'Heading2' 'left' }
function B($d,[string]$text) { $d.items.Add([pscustomobject]@{kind='bullet';text=$text}) }
function T($d,$headers,$rows) { $d.items.Add([pscustomobject]@{kind='table';headers=$headers;rows=$rows}) }
function Cover($d,[string]$chapter,[string]$subtitle) {
    P $d 'WRITTELLE' 'Title' 'center'
    P $d 'PLATFORM CERITA ANONIM DAN PSEUDONIM' 'Heading1' 'center'
    P $d 'LAPORAN PROYEK PENGEMBANGAN APLIKASI MOBILE' 'Heading2' 'center'
    P $d '' 'Normal' 'center'
    P $d $chapter 'Heading1' 'center'
    P $d $subtitle 'Heading2' 'center'
    P $d '' 'Normal' 'center'
    P $d 'Disusun oleh' 'Normal' 'center'
    P $d '[Nama Mahasiswa]' 'Normal' 'center'
    P $d '[NIM]' 'Normal' 'center'
    P $d 'Program Studi Sistem Informasi' 'Normal' 'center'
    P $d '[Nama Institusi]' 'Normal' 'center'
    P $d '2026' 'Normal' 'center'
    $d.items.Add([pscustomobject]@{kind='break'})
}
function New-Report([string]$file,[string]$chapter,[string]$subtitle,[scriptblock]$content) {
    $d=[pscustomobject]@{items=[System.Collections.Generic.List[object]]::new()}
    Cover $d $chapter $subtitle
    & $content $d
    $body=New-Object System.Text.StringBuilder
    foreach($it in $d.items) {
        if($it.kind -eq 'break') { [void]$body.Append('<w:p><w:r><w:br w:type="page"/></w:r></w:p>'); continue }
        if($it.kind -eq 'bullet') {
            $s=Xml $it.text
            [void]$body.Append("<w:p><w:pPr><w:jc w:val=`"both`"/><w:ind w:left=`"360`"/><w:spacing w:after=`"80`" w:line=`"360`" w:lineRule=`"auto`"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii=`"Arial`" w:hAnsi=`"Arial`"/><w:sz w:val=`"22`"/></w:rPr><w:t xml:space=`"preserve`">â€¢  $s</w:t></w:r></w:p>")
            continue
        }
        if($it.kind -eq 'table') {
            $rows=@(,@($it.headers)) + @($it.rows)
            $cols=$it.headers.Count
            $width=[int][Math]::Floor(9360/$cols)
            [void]$body.Append('<w:tbl><w:tblPr><w:tblW w:w="9360" w:type="dxa"/><w:tblLayout w:type="fixed"/><w:tblCellMar><w:top w:w="90" w:type="dxa"/><w:left w:w="100" w:type="dxa"/><w:bottom w:w="90" w:type="dxa"/><w:right w:w="100" w:type="dxa"/></w:tblCellMar><w:tblBorders><w:top w:val="single" w:sz="5" w:color="C8B9A8"/><w:left w:val="single" w:sz="5" w:color="C8B9A8"/><w:bottom w:val="single" w:sz="5" w:color="C8B9A8"/><w:right w:val="single" w:sz="5" w:color="C8B9A8"/><w:insideH w:val="single" w:sz="4" w:color="DED5CA"/><w:insideV w:val="single" w:sz="4" w:color="DED5CA"/></w:tblBorders></w:tblPr><w:tblGrid>')
            for($c=0;$c -lt $cols;$c++){[void]$body.Append("<w:gridCol w:w=`"$width`"/>")}
            [void]$body.Append('</w:tblGrid>')
            for($r=0;$r -lt $rows.Count;$r++) {
                [void]$body.Append('<w:tr><w:trPr><w:cantSplit/></w:trPr>')
                for($c=0;$c -lt $cols;$c++) {
                    $txt=Xml ([string]$rows[$r][$c]);$shade='';$bold=''
                    if($r -eq 0){$shade='<w:shd w:fill="EEE6DC" w:val="clear"/>';$bold='<w:b/>'}
                    [void]$body.Append("<w:tc><w:tcPr><w:tcW w:w=`"$width`" w:type=`"dxa`"/>$shade</w:tcPr><w:p><w:pPr><w:jc w:val=`"left`"/><w:spacing w:after=`"0`"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii=`"Arial`" w:hAnsi=`"Arial`"/><w:sz w:val=`"19`"/>$bold</w:rPr><w:t xml:space=`"preserve`">$txt</w:t></w:r></w:p></w:tc>")
                }
                [void]$body.Append('</w:tr>')
            }
            [void]$body.Append('</w:tbl><w:p/>');continue
        }
        $s=Xml $it.text;$style=$it.style;$align=$it.align
        $sz=if($style -eq 'Title'){'40'}elseif($style -eq 'Heading1'){'30'}elseif($style -eq 'Heading2'){'25'}else{'22'}
        $face=if($style -eq 'Title'){'Georgia'}else{'Arial'}
        $bold=if($style -eq 'Normal') {''} else {'<w:b/>'}
        $spacing=if($style -eq 'Normal'){'<w:spacing w:after="140" w:line="360" w:lineRule="auto"/>'}else{'<w:spacing w:before="200" w:after="100"/>'}
        [void]$body.Append("<w:p><w:pPr><w:pStyle w:val=`"$style`"/><w:jc w:val=`"$align`"/>$spacing</w:pPr><w:r><w:rPr><w:rFonts w:ascii=`"$face`" w:hAnsi=`"$face`"/>$bold<w:sz w:val=`"$sz`"/></w:rPr><w:t xml:space=`"preserve`">$s</w:t></w:r></w:p>")
    }
    $docXml=@"
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1417" w:right="1417" w:bottom="1417" w:left="1701"/><w:cols w:space="708"/></w:sectPr></w:body></w:document>
"@.Trim()
    $styles='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/><w:sz w:val="22"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:rPr><w:rFonts w:ascii="Georgia" w:hAnsi="Georgia"/><w:b/><w:sz w:val="40"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="Heading 1"/><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/><w:b/><w:sz w:val="30"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="Heading 2"/><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial"/><w:b/><w:sz w:val="25"/></w:rPr></w:style></w:styles>'
    $ct='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>'
    $rels='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
    $drels='<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>'
    $path=Join-Path $outDir $file
    if(Test-Path $path){Remove-Item -LiteralPath $path -Force}
    $fs=[IO.File]::Open($path,[IO.FileMode]::Create);$zip=[IO.Compression.ZipArchive]::new($fs,[IO.Compression.ZipArchiveMode]::Create)
    foreach($entry in @(@('[Content_Types].xml',$ct),@('_rels/.rels',$rels),@('word/document.xml',$docXml),@('word/styles.xml',$styles),@('word/_rels/document.xml.rels',$drels))){$ze=$zip.CreateEntry($entry[0]);$sw=[IO.StreamWriter]::new($ze.Open(),[Text.UTF8Encoding]::new($false));$sw.Write($entry[1]);$sw.Dispose()}
    $zip.Dispose();$fs.Dispose();Write-Output $path
}

New-Report 'Bab_1_Perencanaan_dan_Perancangan_Sistem.docx' 'BAB 1' 'Project Planning and System Design' {
    param($d)
    P $d '1  Project Planning and System Design' 'Heading1' 'left'
    P $d 'Bab ini menguraikan masalah, sasaran, kebutuhan, pengguna, rancangan arsitektur, navigasi, UI, basis data, dan akses data Writelle. Susunan mengikuti bab perencanaan pada laporan MyFinance, dengan istilah dan isi yang disesuaikan ke aplikasi.'
    Add-Heading $d '1.1  Introduction to Writelle'
    P $d 'Writelle adalah aplikasi mobile untuk menulis dan membaca cerita dengan pilihan identitas anonim atau nama pena. Pengalaman visualnya memakai pendekatan editorial: tampilan bernuansa kertas, tipografi sastra, dan interaksi yang tidak mengalihkan perhatian dari isi cerita. Source proyek menggunakan Flutter dan Supabase.'
    Add-Heading $d '1.2  Project Background and Objectives'
    P $d 'Media sosial yang berorientasi identitas dan metrik popularitas dapat membuat orang enggan berbagi pengalaman yang personal. Writelle menyediakan ruang menulis cerita panjang dengan kendali atas identitas publik. Tujuan proyek ialah menyederhanakan proses menulis, menjaga kenyamanan membaca, membantu penemuan cerita, serta menyediakan mekanisme keselamatan dan privasi.'
    B $d 'Mendukung draft, edit, publikasi anonim atau nama pena, arsip, dan pemulihan cerita.'
    B $d 'Menyediakan feed, kategori, pencarian, reader, bookmark, like, follow, dan berbagi kutipan.'
    B $d 'Menerapkan autentikasi, RLS, pembatasan role admin, dan audit moderasi.'
    Add-Heading $d '1.3  Functional Requirements'
    P $d 'Kebutuhan berikut dirumuskan dari screen, provider, repository, dan schema yang tersedia. Acceptance evidence menunjukkan bagian proyek yang dapat digunakan untuk menelusuri implementasi.'
    T $d @('ID','Kebutuhan Fungsional','Komponen/Bukti') @(
        @('FR-01','Registrasi, login email, Google sign-in, pemulihan sesi, logout','LoginScreen, AuthRepository, auth provider'),
        @('FR-02','Membuat draft, mengedit, dan menerbitkan cerita dengan mode identitas','StoryEditorScreen, StoryRepository'),
        @('FR-03','Membaca feed, memilih kategori, mencari, dan membuka reader','HomeFeedScreen, SearchScreen, StoryReaderScreen'),
        @('FR-04','Like, bookmark, follow, block, dan berbagi kutipan','Interaction provider, FollowRepository, BlockRepository'),
        @('FR-05','Mengelola profil, avatar, cerita, draft, dan trash','ProfileScreen, EditProfileScreen'),
        @('FR-06','Melaporkan, meninjau, memoderasi, dan mencatat audit','Admin CMS, AdminRepository, RPC database')
    )
    Add-Heading $d '1.4  Non-Functional Requirements'
    P $d 'Persyaratan nonfungsional meliputi kerahasiaan identitas, kontrol akses, keterbacaan, ketahanan jaringan, dan kemudahan pemeliharaan. Target waktu respons atau benchmark tidak dicantumkan sebagai hasil karena perlu diukur pada perangkat dan environment pengujian.'
    T $d @('Area','Aturan Perancangan','Verifikasi') @(
        @('Privasi','Cerita anonim menyamarkan author; draft hanya bagi pemilik','Periksa view publik dan uji lintas akun'),
        @('Keamanan','RLS aktif; operasi admin memeriksa role','Review policy dan uji akses negatif'),
        @('Keterbacaan','Newsreader untuk cerita; Inter untuk UI','Review layar dan text scaling'),
        @('Ketahanan','Cache, indikator jaringan, error, retry','Uji jaringan terputus dan pulih'),
        @('Pemeliharaan','UI, provider, model, repository dipisah','Review struktur dan analyzer')
    )
    Add-Heading $d '1.5  Application Features and User Roles'
    P $d 'Pengunjung dapat membaca cerita publik sesuai aturan akses. Pengguna terautentikasi dapat menulis, menyimpan, mengelola profil, dan berinteraksi dengan cerita. Admin dan curator mendapat operasi CMS sesuai role pada profiles. Pembatasan akses diterapkan di database dan tidak hanya melalui tampilan UI.'
    Add-Heading $d '1.6  Technology Stack Overview'
    T $d @('Lapisan','Teknologi Proyek','Peran') @(
        @('Aplikasi','Flutter, Dart','UI lintas platform'),
        @('State','flutter_riverpod','State async dan koordinasi UI'),
        @('Backend','supabase_flutter','Auth, PostgreSQL, Storage, Realtime'),
        @('Media','image_picker','Pemilihan avatar dan cover'),
        @('Cache','shared_preferences, path_provider','Preferensi dan penyimpanan lokal'),
        @('Integrasi','google_sign_in, share_plus, connectivity_plus','OAuth, share, status jaringan'),
        @('Tipografi','google_fonts: Newsreader dan Inter','Judul/cerita dan antarmuka')
    )
    Add-Heading $d '1.7  High-Level System Architecture'
    P $d 'Screen Flutter membaca state dari Riverpod provider. Provider memanggil repository; repository mengakses Supabase Auth, tabel, view, RPC, Storage, dan Realtime. PostgreSQL RLS mengendalikan akses. Cache lokal digunakan untuk membantu tampilan saat jaringan berubah.'
    Add-Heading $d '1.8  Application Use Case'
    P $d 'Pembaca/penulis dapat mendaftar, membaca dan mencari cerita, menulis draft, menerbitkan anonim atau menggunakan nama pena, mengedit cerita, memberi like, menyimpan bookmark, follow/block, melaporkan konten, dan mengelola profil. Admin/curator meninjau report, memoderasi cerita, mengelola kategori/role/trash, serta memeriksa audit.'
    Add-Heading $d '1.9  Application Navigation Flow'
    P $d 'Alur dimulai dari splash dan onboarding. Auth state menentukan apakah aplikasi menampilkan login atau MainShellScreen. Navigasi utama menampilkan Home, Explore, Pen, Keepsakes, dan Profile. Tab Pen membuka editor; kartu cerita membuka reader; menu reader menyediakan share, report, dan tindakan author seperti edit atau hapus.'
    Add-Heading $d '1.10  UI/UX Wireframe Design'
    P $d 'Palet aplikasi memakai warm ivory, soft parchment, warm sand, espresso, muted cocoa, burnt sienna, dan deep olive. Newsreader digunakan untuk judul/isi sastra, sedangkan Inter untuk kontrol dan metadata. Wireframe aktual disusun untuk Home Feed, Explore, Story Reader, Story Editor, Keepsakes, dan Profile pada board FigJam Writelle.'
    Add-Heading $d '1.11  Database Entity Relationship Design'
    P $d 'Entitas inti meliputi auth.users, profiles, categories, stories, likes, bookmarks, follows, reports, curator_audit_logs, platform_config, serta blocks jika migration blocks sudah diterapkan. profiles.id merujuk auth.users.id; stories.user_id juga merujuk auth.users.id dan stories.category_id merujuk categories.id. Relasi follow/block menghubungkan dua user.'
    Add-Heading $d '1.12  Data API and Access Specification'
    T $d @('Operasi','Resource','Tujuan') @(
        @('SELECT','public_stories_view','Feed publik dengan author anonim tersamarkan'),
        @('CRUD terbatas','stories','Draft dan cerita sesuai kepemilikan/policy'),
        @('SELECT/INSERT/DELETE','likes, bookmarks, follows, blocks','Interaksi pengguna'),
        @('INSERT dan review terotorisasi','reports','Laporan konten'),
        @('RPC','Fungsi admin pada schema','Moderasi, role, restore, penghapusan')
    )
}

New-Report 'Bab_2_Persiapan_Lingkungan_Pengembangan.docx' 'BAB 2' 'Development Environment Setup' {
    param($d)
    P $d '2  Development Environment Setup' 'Heading1' 'left'
    P $d 'Bab ini mencatat persiapan toolchain, dependensi, struktur source, konfigurasi Supabase, dan langkah verifikasi untuk mengembangkan Writelle.'
    Add-Heading $d '2.1  Project and SDK Configuration'
    P $d 'Nama paket proyek pada pubspec.yaml adalah writtle, versi 1.0.4+5, dengan constraint Dart ^3.13.5. Repository menyertakan target Android, iOS, web, Windows, Linux, dan macOS. Pengujian dan klaim deployment harus menyebut platform yang benar-benar dijalankan.'
    Add-Heading $d '2.2  Installing Required Flutter Packages'
    T $d @('Paket','Pemakaian') @(
        @('flutter_riverpod','State management dan dependency injection'),
        @('supabase_flutter','Auth dan akses layanan Supabase'),
        @('google_fonts','Font Newsreader dan Inter'),
        @('image_picker','Pemilihan gambar cover/avatar'),
        @('shared_preferences / path_provider','Cache dan penyimpanan lokal'),
        @('connectivity_plus','Pemantauan konektivitas'),
        @('share_plus','Berbagi cerita dan kutipan'),
        @('google_sign_in','Alur autentikasi Google'),
        @('crypto','Utilitas kriptografi yang digunakan aplikasi')
    )
    Add-Heading $d '2.3  Organizing the Flutter Project Structure'
    T $d @('Direktori','Isi','Tanggung Jawab') @(
        @('lib/core','theme, widgets, cache, services, utils','Komponen umum dan layanan lintas fitur'),
        @('lib/models','story, profile, category, admin','Representasi data aplikasi'),
        @('lib/providers','auth, feed, ethos, interactions','State dan koordinasi layar'),
        @('lib/repositories','auth, story, follow, block, admin','Akses data/domain'),
        @('lib/screens','auth, feed, reader, editor, profile, admin','Layar berdasarkan fitur'),
        @('supabase','schema dan SQL migrations','Tabel, view, policy, function'),
        @('test','unit dan widget','Validasi fungsi dan antarmuka')
    )
    Add-Heading $d '2.4  Configuring Supabase Values'
    P $d 'Konstanta koneksi dikelola melalui SupabaseConstants. Sebelum run/build, URL dan kunci publik perlu cocok dengan project environment. Kredensial administratif seperti service_role tidak boleh disertakan dalam aplikasi klien.'
    Add-Heading $d '2.5  Configuring Authentication Redirects'
    P $d 'Email/password ditangani Supabase Auth. Google Sign-In memakai plugin native untuk memperoleh ID token, lalu mengirimkannya ke Supabase melalui signInWithIdToken. Konfigurasi Google OAuth client dan provider Supabase harus cocok dengan platform; jangan mencantumkan token atau secret dalam laporan.'
    Add-Heading $d '2.6  Preparing Database and Storage'
    P $d 'Schema inti tersedia di supabase/schema.sql; perbaikan lanjutan ada sebagai SQL migration terpisah. Pastikan tabel, view, trigger, RPC, RLS, Storage bucket/policy, dan Realtime publication yang dibutuhkan sudah diterapkan sebelum menjalankan alur penuh.'
    Add-Heading $d '2.7  Preparing Development Data'
    P $d 'Schema melakukan seed kategori Reflections, Romance, Life Lessons, Fiction, dan Confessions. Untuk demo, siapkan akun dan cerita fiktif. Screenshot tidak boleh menunjukkan email, token, atau data pribadi.'
    Add-Heading $d '2.8  Environment Setup Commands'
    T $d @('Perintah','Kegunaan','Bukti') @(
        @('flutter doctor','Memeriksa SDK/toolchain','Output versi aktual'),
        @('flutter pub get','Menyelesaikan dependency','pubspec.lock'),
        @('flutter analyze','Analisis statis','Log analyzer'),
        @('flutter test','Unit dan widget tests','Ringkasan test aktual'),
        @('flutter run','Menjalankan aplikasi','Perangkat/platform uji')
    )
    Add-Heading $d '2.9  Development Environment Verification'
    P $d 'Verifikasi minimal mencakup build debug, onboarding, auth, pemuatan kategori/feed, penyimpanan draft, pemilihan cover, dan logout. Jika backend tidak dapat diakses, catat batasan tersebut; jangan menyebut integrasi remote berhasil tanpa bukti.'
}

New-Report 'Bab_3_Implementasi_Database_dan_CMS.docx' 'BAB 3' 'Database and CMS Implementation' {
    param($d)
    P $d '3  Database and CMS Implementation' 'Heading1' 'left'
    P $d 'Bab ini merinci schema Supabase Writelle berdasarkan SQL proyek, relasi antarentitas, kontrol RLS, view publik, dan CMS moderasi.'
    Add-Heading $d '3.1  Database Design Overview'
    P $d 'Database menggunakan PostgreSQL pada Supabase. auth.users mengelola identitas login; public.profiles menyimpan nama pena dan metadata publik; tabel lain menyimpan cerita dan interaksi. UUID menjadi pengenal utama pada sebagian besar tabel.'
    Add-Heading $d '3.2  Profiles and Categories'
    T $d @('Tabel','Kolom Utama','Aturan') @(
        @('profiles','id, pen_name, bio, avatar_url, role, created_at, updated_at','id FK auth.users; nama pena unik; role user/admin/curator'),
        @('categories','id, name, slug, description, created_at','name dan slug unik; kategori seed di schema')
    )
    P $d 'Trigger on_auth_user_created memanggil handle_new_user untuk membuat profil setelah pendaftaran. Nama pena awal berasal dari metadata provider atau fallback unik. Form baru memperbarui nama pena setelah sesi tersedia; jika konfirmasi email belum menghasilkan sesi, nama pena fallback dapat tetap dipakai sampai profil diperbarui.'
    Add-Heading $d '3.3  Stories Table and Lifecycle'
    T $d @('Kolom','Tipe/Aturan','Fungsi') @(
        @('id','UUID PK','ID cerita'),
        @('user_id','UUID FK auth.users','Pemilik internal'),
        @('category_id','UUID FK categories','Kategori'),
        @('title','VARCHAR(120)','Judul'),
        @('content','TEXT','Isi cerita'),
        @('cover_url','TEXT nullable','Referensi cover'),
        @('is_anonymous','BOOLEAN default true','Pilihan identitas publik'),
        @('status','draft/published/archived/moderated','Status cerita'),
        @('views_count','INTEGER default 0','Jumlah pembacaan'),
        @('published_at, deleted_at','TIMESTAMPTZ nullable','Waktu terbit dan soft-delete')
    )
    P $d 'Draft bersifat privat. Cerita published yang tidak memiliki deleted_at dapat ditampilkan pada feed publik. Status moderated atau archived mencegah konten muncul pada view publik.'
    Add-Heading $d '3.4  Interaction Tables'
    T $d @('Tabel','Kolom Relasi','Constraint/Peran') @(
        @('likes','story_id, user_id','Unique per story/user'),
        @('bookmarks','story_id, user_id','Unique per story/user'),
        @('follows','follower_id, following_id','Relasi dua user; unique pair'),
        @('blocks','blocker_id, blocked_id','Relasi blokir pada migration tambahan'),
        @('reports','story_id, reporter_id, reason, details, status','Unique per story/reporter')
    )
    Add-Heading $d '3.5  Audit and Platform Configuration'
    P $d 'curator_audit_logs menyimpan curator_id, action, target_type, target_id, serta timestamp. platform_config menyimpan konfigurasi berbentuk JSONB. Fungsi schema mendukung validasi admin, perubahan role, moderasi, restore, penghapusan, retensi, dan pembaruan status report.'
    Add-Heading $d '3.6  Public Stories View and Anonymity'
    P $d 'public_stories_view menampilkan cerita berstatus published yang tidak dihapus. Untuk is_anonymous=true, author_name menjadi Anonymous dan author_avatar_url NULL. Pemilik cerita tetap tersimpan pada tabel internal untuk validasi ownership, tetapi tidak ditampilkan oleh view publik.'
    Add-Heading $d '3.7  Row Level Security and Policies'
    P $d 'RLS diaktifkan pada tabel inti. Untuk menjaga anonimitas, tabel stories harus dibaca langsung hanya oleh pemilik/admin, sedangkan publik memakai public_stories_view. Mutasi kategori dibatasi ke admin/curator dan Storage memerlukan autentikasi serta pembatasan folder pemilik. Terapkan schema yang telah diperbarui lalu verifikasi pada project Supabase.'
    Add-Heading $d '3.8  Indexes and Realtime'
    P $d 'Index tersedia untuk feed berdasarkan status dan published_at, kategori, user_id, likes, bookmarks, reports, serta audit log. Schema mendaftarkan tabel terpilih ke Supabase Realtime. Migration integritas menambah constraint dan index untuk mengurangi duplikasi serta mempercepat relasi.'
    Add-Heading $d '3.9  Admin CMS'
    T $d @('Tab','Tanggung Jawab') @(
        @('Pulse','Ringkasan statistik'),
        @('Realms','Kategori'),
        @('Scribes','Author dan role'),
        @('Scrolls','Cerita'),
        @('Moderation','Report dan moderasi konten'),
        @('Trash','Restore dan penghapusan'),
        @('Audit Logs','Riwayat tindakan admin/curator')
    )
    Add-Heading $d '3.10  Database Verification Cases'
    T $d @('Skenario','Hasil yang Diharapkan') @(
        @('Akun lain meminta draft','Baris tidak terlihat/ditolak RLS'),
        @('Cerita anonim diminta lewat view','Author anonim dan avatar NULL'),
        @('Interaksi duplikat','Unique constraint menolak duplikasi'),
        @('User biasa menjalankan RPC admin','Operasi ditolak'),
        @('Story moderated/archived','Tidak muncul di view publik')
    )
}

New-Report 'Bab_4_Implementasi_Autentikasi_dan_Profil.docx' 'BAB 4' 'Authentication and Profile Implementation' {
    param($d)
    P $d '4  Authentication and Profile Implementation' 'Heading1' 'left'
    P $d 'Bab ini menjelaskan autentikasi Supabase, integrasi Google OAuth, session state, perlindungan fitur, dan manajemen profil Writelle.'
    Add-Heading $d '4.1  Supabase Auth Initialization'
    P $d 'Supabase client disiapkan sebelum screen menggunakan repository/provider. AuthRepository menjadi jalur operasi registrasi, login, logout, OAuth, reset password, dan perubahan profil.'
    Add-Heading $d '4.2  Login and Registration Screen'
    P $d 'LoginScreen menyediakan mode sign in dan create account, email/password, validasi input, lupa password, tombol Google, tautan Terms of Service dan Privacy Policy, serta pesan hasil operasi. Registrasi meminta nama pena dan konfirmasi password.'
    Add-Heading $d '4.3  Registration Lifecycle'
    P $d 'Akun dibuat melalui Supabase Auth. Trigger database membuat profile baru menggunakan metadata provider atau nama pena fallback. Provider profil disegarkan setelah autentikasi. Jika email confirmation aktif, pengguna mengikuti proses verifikasi yang ditentukan Supabase.'
    Add-Heading $d '4.4  Login and Session Management'
    P $d 'authStateProvider memantau perubahan session. Setelah login, aplikasi menyegarkan profil, feed, bookmark, draft, trash, dan interaksi berdasarkan user aktif. Logout menutup session agar halaman berikutnya tidak memakai state akun sebelumnya.'
    Add-Heading $d '4.5  Google OAuth'
    P $d 'Google Sign-In native dimulai dari AuthRepository, memperoleh Google ID token, lalu memanggil Supabase Auth signInWithIdToken. Perubahan session mengaktifkan state autentikasi; redirect browser bukan mekanisme login utama.'
    Add-Heading $d '4.6  Profile Data and Editing'
    T $d @('Field','Kegunaan') @(
        @('pen_name','Nama publik saat cerita tidak anonim'),
        @('bio','Deskripsi singkat profile'),
        @('avatar_url','Avatar untuk profile dan cerita bernama'),
        @('role','Hak akses user/admin/curator'),
        @('created_at / updated_at','Metadata waktu profile')
    )
    P $d 'EditProfileScreen mengubah data profil dan avatar. PublicProfileScreen menampilkan profil yang dapat dikunjungi. Cerita anonim tidak membuka tautan ke profile author.'
    Add-Heading $d '4.7  Auth Guard and Guest Access'
    P $d 'WrittleAuthGuard meminta autentikasi saat tindakan memerlukan akun. Pembacaan konten publik dapat diakses sesuai view dan policy. Otorisasi database tetap menjadi perlindungan utama meskipun kontrol UI disembunyikan.'
    Add-Heading $d '4.8  Password Recovery, Logout, and Account Deletion'
    P $d 'Layar auth menyediakan reset password dan pengaturan password baru. Logout memanggil Supabase Auth dan mengembalikan aplikasi ke alur login. Account deletion mengikuti halaman kebijakan penghapusan serta operasi backend yang dikonfigurasi.'
    Add-Heading $d '4.9  Authentication Test Matrix'
    T $d @('Skenario','Expected Result','Evidence') @(
        @('Email tidak valid','Form menolak input','Auth validation test'),
        @('Password tidak memenuhi syarat','Pesan validasi tampil','Widget/manual test'),
        @('Login berhasil','Shell dan profile tersedia','Auth flow'),
        @('Email confirmation aktif','Instruksi verifikasi jelas','Supabase configuration'),
        @('Google callback','Session berhasil dipulihkan','Device test'),
        @('Pergantian akun','Data akun sebelumnya tidak tampil','Session switch test')
    )
}

New-Report 'Bab_5_Integrasi_Data_dan_API_Supabase.docx' 'BAB 5' 'Supabase Data API Integration' {
    param($d)
    P $d '5  Supabase Data API Integration' 'Heading1' 'left'
    P $d 'Bab ini memetakan model, provider, repository, operasi data, error handling, cache, sinkronisasi offline, dan Realtime pada aplikasi Writelle.'
    Add-Heading $d '5.1  Data Access Architecture'
    P $d 'Screen berkomunikasi dengan provider Riverpod; provider memanggil repository; repository mengakses Supabase dan mengubah record menjadi model. Pembagian tersebut memisahkan UI dari request data dan aturan domain.'
    T $d @('Repository/Provider','Tanggung Jawab') @(
        @('StoryRepository','Feed, explore, detail, draft, publish, edit, trash, report, cover'),
        @('AuthRepository','Auth session, OAuth, profil, logout'),
        @('FollowRepository / BlockRepository','Relasi follow dan block'),
        @('AdminRepository','CMS, reports, author, moderation, audit, trash'),
        @('Feed providers','Kategori, feed, explore, own stories, drafts, bookmarks'),
        @('Interaction provider','Like, bookmark, view, optimistic state')
    )
    Add-Heading $d '5.2  Dart Model Mapping'
    P $d 'StoryModel memetakan konten, kategori, author display, waktu, cover, status, counter, dan state interaksi. CategoryModel dan UserProfileModel memetakan kategori/profil. Model admin memetakan statistik, report, author, dan audit. Field publik dapat bernilai null karena public view memang membatasi proyeksi data.'
    Add-Heading $d '5.3  Read Operations'
    P $d 'Feed meminta cerita publik menurut status dan urutan terbit. Explore menambahkan filter kategori dan pencarian. Reader meminta detail dan menampilkan estimasi waktu baca. Profile memuat cerita penulis, sedangkan draft/trash memakai user yang sedang login.'
    Add-Heading $d '5.4  Create, Update, and Story Lifecycle'
    T $d @('Aksi','Perubahan','Kontrol Akses') @(
        @('Save draft','status draft','Pemilik dan RLS'),
        @('Publish','status published, published_at','Validasi editor dan policy'),
        @('Edit','title, content, category, cover, anonymity','Pemilik/admin sesuai policy'),
        @('Move to trash','deleted_at/status sesuai alur','Pemilik dan retention rule'),
        @('Restore/hard delete','RPC/repository admin atau user','Ownership/role database')
    )
    Add-Heading $d '5.5  Query and Social Interactions'
    P $d 'Like dan bookmark menggunakan relasi story-user serta unique constraint. Follow dan block menghubungkan dua pengguna. Report mengirim reason dan details opsional. Policy server tetap menentukan apakah operasi diterima.'
    Add-Heading $d '5.6  Error Handling and Connectivity'
    P $d 'Error autentikasi dan request ditampilkan sebagai pesan yang dapat dipahami. ConnectivityService dan banner memberi status jaringan. Perilaku retry berbeda menurut operasi; jangan menganggap perubahan cerita tersimpan atau tersinkron otomatis saat offline tanpa memeriksa hasil operasi.'
    Add-Heading $d '5.7  Cache and Offline Synchronization'
    P $d 'StoryOfflineCache menyimpan cerita untuk akses baca, cache cover/gambar menghindari unduhan berulang, dan OfflineSyncService mengantrekan like, bookmark, dan follow untuk dicoba kembali saat koneksi pulih. Draft dan perubahan isi cerita tidak termasuk antrean sinkronisasi tersebut. Data lokal harus mengikuti pergantian akun dan status sinkron.'
    Add-Heading $d '5.8  Supabase Realtime'
    P $d 'MainShellScreen berlangganan perubahan stories, likes, bookmarks, profiles, dan follows. AdminCmsScreen memiliki subscription terpisah untuk reports, stories, categories, profiles, dan curator_audit_logs. Event diterjemahkan menjadi pembaruan provider/feed. Subscription dilepas saat tidak lagi diperlukan.'
    Add-Heading $d '5.9  API Verification Matrix'
    T $d @('Operasi','Resource','Pemeriksaan') @(
        @('Read feed','public_stories_view','Hanya published dan belum dihapus'),
        @('Read draft','stories','Hanya pemilik'),
        @('Bookmark','bookmarks + stories','Isolasi akun aktif'),
        @('Submit report','reports','Tidak duplikat; admin dapat meninjau'),
        @('Moderate','RPC + stories','Role sesuai dan feed terbarui'),
        @('Realtime','Supabase publication','Event masuk dan channel dibersihkan')
    )
}

Write-Output "Generated Bab 1-5 in $outDir"


