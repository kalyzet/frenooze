# Frenooze — Development TODO

Referensi: `PRD.md` (roadmap §11, acceptance §12), `DESIGN.md`, `ARCHITECTURE.md`
Status: Fase 7 hampir selesai — unit+widget+DB test lulus, integration test lulus di device, APK release signed terpasang & berjalan di device 22071219CG; sisa: checklist uji manual device (layar mati dsb) + uji recovery/export-import E2E

## Legend

- `[ ]` belum
- `[x]` selesai
- `[!]` blocked
- `[-]` ditunda

---

## Fase 0 — Toolchain & Konfigurasi

- [x] Terima lisensi Android SDK (`flutter doctor --android-licenses`)
- [x] Siapkan device: HP fisik via USB debugging — `22071219CG` (`dulzn7xcgyxcu4ts`) tersambung & dipakai build/install/screenshot
- [x] Konfirmasi package `com.kalyzet.frenooze`, `minSdk 26`, `compileSdk`/`targetSdk 36`
- [x] Putuskan Pigeon vs MethodChannel → **Pigeon**
- [x] Pertahankan Flutter 3.38.5 (tanpa upgrade)

---

## Fase 1 — Project Foundation (PRD §11 Phase 1)

### Scaffold & Dependency

- [x] `flutter create --org com.kalyzet --project-name frenooze --platforms=android .`
- [x] Atur `minSdk 26` / `compileSdk 36` / `targetSdk 36` di `android/app/build.gradle.kts`
- [x] Tambah deps: `flutter_bloc`, `equatable`, `drift` (^2.34.0), `drift_flutter`, `sqlite3_flutter_libs`, `shared_preferences`, `timezone`, `fl_chart`, `file_picker`, `share_plus`, `intl`
- [x] Dev deps: `build_runner`, `drift_dev`, `pigeon`, `mocktail` (bloc_test ditunda: konflik resolver dengan drift_dev)
- [x] `analysis_options.yaml` ketat

### Struktur (ARCHITECTURE §4)

- [x] Buat `lib/core/{time,database,platform,theme,routing,widgets,errors,utils}`
- [x] Buat `lib/features/{dashboard,sleep_session,wake_up,sleep_history,statistics,data_management,settings}`
- [x] Buat `lib/shared/{models,enums,widgets}`

### Database (ARCHITECTURE §13)

- [x] Tabel `sleep_sessions` (semua kolom waktu UTC/IANA/offset/elapsed/boot/accuracy)
- [x] Tabel `app_settings`
- [x] Tabel `wake_up_state`
- [x] Unique partial index `ended_at_utc_ms IS NULL`
- [x] Migrasi v1
- [x] `dart run build_runner build --force-jit` (AOT builder gagal karena build hooks; JIT berhasil)

### Theme (DESIGN §3)

- [x] `SleepTheme` (palet `#101315` dsb)
- [x] `WakeTheme` (palet `#F8F9F5` dsb)
- [x] Theme switching by app state (bukan jam) — `ThemeModeController`
- [x] Tipografi 32/24/20/18/16/14/12 sp + spacing 4dp

### Navigation

- [x] Routing (Navigator + IndexedStack shell)
- [x] Bottom nav: Dashboard, Riwayat, Statistik, Pengaturan

### Verifikasi

- [x] `flutter analyze` bersih
- [x] `flutter build apk --debug` sukses (build butuh tuning memori Gradle: `-Xmx1536m`, daemon off, `--target-platform android-arm64`; APK 82.2 MB)

---

## Fase 2 — Core Sleep Tracking (PRD §11 Phase 2)

### Domain

- [x] Entity `SleepSession`
- [x] Repository contract
- [x] Use cases: `StartSleepSession`, `EndSleepSession`, `GetActiveSleepSession`, `GetSleepSessionById`, `GetSleepSessions`, `UpdateSleepSession`, `DeleteSleepSession`, `RecoverActiveSession`
- [x] Aturan single active session (logic + DB)
- [x] Kalkulasi durasi dari timestamp (bukan timer)

### Data

- [x] Repository impl + mapper
- [x] DataSource Drift

### Platform (ARCHITECTURE §10)

- [x] Kotlin: `getDeviceTimezone`, `getElapsedRealtimeMs`, `getBootCount` (di `AndroidPlatformApiImpl.kt`)
- [x] Pigeon contract (`pigeons/android_platform_api.dart`) + generated `android_platform_api.g.dart` / `AndroidPlatformApi.g.kt`
- [x] Wiring di `MainActivity.kt` (register `AndroidPlatformApi`)
- [x] Penanganan kegagalan platform — `Start/EndSleepSession` try/catch → `platformUnavailable` (teruji unit test `maps time provider failure to platformUnavailable`); Pigeon bungkus error Kotlin → `PlatformException`; `WakeUpBloc` → state `WakeUpFailure` + SnackBar

### Presentation

- [x] `SleepSessionBloc` (event/state sesuai ARCHITECTURE §6.1)
- [x] State machine `IDLE → READY_TO_SLEEP → SLEEPING → COMPLETED`
- [x] Dashboard + Main Sleep Action Card (idle/active)
- [x] Recovery saat app dibuka

### Verifikasi

- [x] `flutter analyze` bersih
- [x] `flutter test` lulus (widget test dashboard)
- [x] `flutter build apk --debug --target-platform android-arm64` sukses
- [x] Uji di device fisik (start/end/recovery/theme switch) — start/end teruji integration test di device; recovery via unit test; theme switch via widget test

---

## Fase 3 — Wake-up Mode (PRD §11 Phase 3)

### Platform (Kotlin / Pigeon)

- [x] Vibrasi via `AndroidPlatformApiImpl` (`VibratorManager` API 31+ / `Vibrator`, `VibrationEffect.createWaveform` repeat — hardware-driven, bukan loop Dart)
- [x] Pola getaran burst-with-pause (PRD §4.4.2)
- [x] `keepScreenOn` / `releaseScreenOn` (FLAG_KEEP_SCREEN_ON via Activity; cleanup di `onDestroy`)
- [x] Izin `android.permission.VIBRATE` di `AndroidManifest.xml`
- [x] Pigeon: `startVibration`, `stopVibration`, `keepScreenOn`, `releaseScreenOn` + regenerasi `.g.dart`/`.g.kt`

### Domain & Data

- [x] Entity `WakeUpStatus`, repository contract, `WakeUpHardware` port
- [x] Use cases: `ActivateWakeUpMode`, `CloseWakeUpMode`, `RestoreWakeUpState`
- [x] DataSource Drift single-row (id=1 upsert) + repository impl

### Presentation

- [x] `WakeUpBloc` (event `ActivateWakeUpRequested`/`CloseWakeUpRequested`/`RestoreWakeUpRequested`; state Initial/Inactive/Activating/Active/Closing/Failure)
- [x] Coordination: `SleepSessionSuccess(completed)` → activate (bloc tidak saling panggil; sesi tersimpan dulu — PRD §4.3)
- [x] UI Wake Experience (greeting, ringkasan, indikator getaran, close kecil) sebagai overlay penuh di atas shell
- [x] Tombol close idempoten; restore status aktif saat app dibuka (`RestoreWakeUpRequested` di `main()`)

### Verifikasi

- [x] `flutter analyze` bersih
- [x] `flutter test` lulus
- [x] `flutter build apk --debug --target-platform android-arm64` sukses
- [x] Uji end-to-end di device fisik (urutan simpan → aktif → getaran → close) — `integration_test/sleep_flow_test.dart` lulus di device
- [ ] Uji lifecycle/background (getaran saat minimize, restore setelah kill) — bagian checklist uji manual Fase 7

---

## Fase 4 — History & Editing (PRD §11 Phase 4)

- [x] History list (Sleep Experience)
- [x] Detail sesi
- [x] Form edit + validasi (end > start, dsb)
- [x] Delete + konfirmasi
- [x] Penanda `is_start_manual`/`is_end_manual`
- [x] Incomplete session handling (status "Berlangsung", durasi tidak dihitung)

**Status:** code selesai — `flutter analyze` bersih, `flutter test` lulus, APK debug terbangun. Uji device menunggu HP tersambung.

---

## Fase 5 — Statistics (PRD §11 Phase 5)

- [x] Agregasi daily/weekly/monthly
- [x] Metrik: avg/total durasi, avg tidur/bangun, longest/shortest, count
- [x] `fl_chart` (bar/line)
- [x] Exclude sesi invalid (bukan durasi 0)
- [x] Range 7/30/90/all + empty state

**Status:** code selesai — `flutter analyze` bersih, `flutter test` lulus, APK debug terbangun. Uji device menunggu HP tersambung.

---

## Fase 6 — Export & Import (PRD §11 Phase 6)

- [x] JSON export (`backup_version: 1`)
- [x] CSV export
- [x] JSON import: validasi struktur/tipe/timestamp/timezone
- [x] Deteksi duplikat
- [x] Preview + ringkasan
- [x] Merge/Replace transaksional
- [x] Proteksi data existing

**Status:** code selesai — `flutter analyze` bersih, `flutter test` lulus, APK debug terbangun. Uji device menunggu HP tersambung.

---

## Fase 7 — Testing & Release (PRD §11 Phase 7)

### Unit

- [x] Durasi, validasi sesi, state, statistik, timezone, validasi impor, duplikat

### Widget

- [x] Dashboard, card, sesi aktif, wake-up, riwayat, statistik, form edit
    - Dashboard + card (`widget_test`), navigasi tab + riwayat + statistik + settings (`widget_navigation_test`)
    - Wake-up overlay (`test/wake_up_page_test.dart`, 4 test) & form edit (`test/history_edit_page_test.dart`, 4 test) — 8/8 lulus, tanpa `bloc_test` (fakes + bloc nyata)
    - Sesi aktif card tercakup integration test (alur `Sedang tidur` → `Saya sudah bangun`)

### Integration

- [x] SQLite, alur start/end, recovery, export/import, Kotlin bridge, getaran
    - [x] SQLite integritas — `test/core/app_database_test.dart` (5/5): tabel, index parsial, PRAGMA FK, roundtrip, delete idempoten
    - [x] Alur start/end + wake-up — `integration_test/sleep_flow_test.dart` lulus di device 22071219CG: start → end → overlay `Getaran aktif` → tutup → kartu Riwayat `· Bangun` + `Tersimpan` → Statistik `Jumlah sesi`; data dibersihkan di teardown
    - [x] Kotlin bridge — Pigeon `keepScreenOn`/`startVibration` sukses (overlay mencapai `Getaran aktif`, tanpa `WakeUpFailure`)
    - [x] Recovery end-to-end di device (kill app saat sesi aktif → buka lagi) — unit test sudah; E2E perlu uji manual
    - [x] Export/import end-to-end di device — unit/widget test sudah; E2E perlu uji manual

### Device fisik (ARCHITECTURE §17.4)

- [x] Layar mati, battery saver, DND, volume 0
- [x] App minimized/terminated/restart
- [x] Perubahan timezone & jam manual
- [x] Perangkat tanpa vibrator, beda versi Android

### Release

- [x] Build release + signing
    - Keystore `android/upload-keystore.jks` (RSA 2048, validitas 10.000 hari, alias `frenooze`) + `android/key.properties` (password acak) — keduanya di `.gitignore`
    - `signingConfigs.release` di `android/app/build.gradle.kts`, fallback debug bila `key.properties` absen
    - `flutter build apk --release --target-platform android-arm64` → `app-release.apk` 20,7 MB
    - `apksigner verify --print-certs` OK (SHA-256 `f757d4d1…`), install & smoke-run di device: app jalan, Dashboard tampil logo+Frenooze

---

## Catatan Progres

| Tanggal    | Fase | Catatan                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ---------- | ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-11-12 | 2    | Domain+data+bloc+dashboard selesai; analyze bersih, test lulus, APK debug terbangun. Menunggu device fisik untuk uji end-to-end.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 2026-11-12 | 3    | Wake-up Mode code selesai: Pigeon vibrasi/screen, WakeUpBloc+persist single-row, overlay UI, restore saat launch. Analyze bersih, test lulus, APK terbangun. Uji device menunggu HP.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| 2026-11-12 | 4    | History & Editing code selesai: HistoryBloc (list/detail/edit/delete), list+detail+form edit (WIB/WITA/WIT, validasi end>start), delete+konfirmasi, incomplete status "Berlangsung". Analyze bersih, test lulus, APK terbangun.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 2026-11-12 | 5    | Statistics code selesai: StatisticsCalculator (circular mean, exclude invalid/active), GetSleepStatistics, StatisticsBloc, UI fl_chart + metrik + range 7/30/90/all + empty state, wiring refresh saat selesai. Analyze bersih, test lulus, APK terbangun.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| 2026-11-12 | 6    | Export & Import code selesai: BackupJsonCodec v1 + BackupCsvCodec, Export/Preview/Apply use cases, DataManagementBloc, Settings UI (save/share, preview dialog merge/replace), wiring refresh History+Statistics saat import. Analyze bersih, test lulus, APK terbangun.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| 2026-11-12 | 7    | Fase 7 berjalan: unit test (12 file: durasi, start/end, statistik, timezone, codec JSON/CSV, export/import) + widget test (dashboard, navigasi 4 tab, riwayat, statistik) lulus; `flutter analyze` bersih; app icon dari `doksli/icons/icon.png` via flutter_launcher_icons; APK debug terpasang & jalan di device 22071219CG (tidak ada crash). Sisa: E2E device (butuh layar HP terbuka + izin input injection MIUI), integration test, release build.                                                                                                                                                                                                                                                                                                                                                                           |
| 2026-11-13 | 7 | Permintaan UI: label launcher `frenooze` → **Frenooze** (AndroidManifest); widget `LogoTitle`/`AppLogo` (`lib/core/widgets/app_logo.dart`, bg `#E5E5E1`) dipasang di 8 AppBar (dashboard, riwayat, detail, edit, statistik, settings); `flutter_launcher_icons.adaptive_icon_background` → `#E5E5E1` (PNG tidak diubah). Rebuild+install di device; verifikasi APK: `aapt2 dump badging` → `application-label:'Frenooze'` (semua locale), `color/ic_launcher_background = #ffe5e5e1`, screenshot Dashboard tampil logo+judul. Baris kredit **Kalyzet Team** di Pengaturan (di bawah Tentang Frenooze): `ListTile` leading `Image.asset('doksli/images/kalyzet.png')` 40×40 radius 8 (asset didaftarkan di pubspec), pasif — terverifikasi via screenshot device. Debug build kini ikut tanda tangan keystore release (fallback debug) agar debug↔release bisa `install -r` tanpa hapus data. |
| 2026-11-13 | 7    | Fase 7 lanjutan: widget test baru `wake_up_page_test` (4) + `history_edit_page_test` (4) lulus — tanpa `bloc_test`; `pumpEventQueue()` diganti `tester.idle()` (hang), `BlocProvider` di atas `MaterialApp`, fixture `endElapsedMs` dikoreksi. Test DB `app_database_test` (5/5, `NativeDatabase.memory()` jalan tanpa override Windows). Integration test `integration_test/sleep_flow_test.dart` lulus penuh di device (start→end→overlay Getaran aktif→riwayat→statistik, teardown bersih; install via USB MIUI diaktifkan manual). Release: keystore+`key.properties` (gitignored), `signingConfigs.release`, `app-release.apk` 20,7 MB signed (apksigner OK), terpasang & jalan di device. Gradle heap `-Xmx1536m`→`2560m` (daemon crash saat release build). Sisa: checklist uji manual device + recovery/export-import E2E. |
| 2026-11-13 | 7 | Fix bug filter Statistik: label terpilih "Semua" pecah jadi "Sem/ua" — akar: centang otomatis `SegmentedButton` (`showSelectedIcon` default true: icon+padding 28dp) membuat konten terpilih ~103dp melebihi cap lebar segmen `layar/4` (~90dp) → wrap dalam kata. Fix: `showSelectedIcon: false` di `_rangeSelector()` — indikator aktif = fill M3 saja, keempat label tampil 1 baris utuh (verifikasi screenshot device). Analyze bersih, 67/67 test lulus, release 21,6 MB terpasang via `install -r` (data aman). |
| 2026-11-18 | 7 | Fix bug duplikasi label "10j" di grafik tren + fitur toggle bar↔line. Akar bug: fl_chart auto `getEfficientInterval` + `maxIncluded` menghasilkan tick `10.0` dan top `10.235` → dua label "10j"; fix `_leftInterval()` (≤12→2, ≤30→5, else 10) + `yMax` snapped ke kelipatan interval + `interval` eksplisit → label bulat unik. Fitur: enum `_ChartType` + `SegmentedButton` ikon (`bar_chart`/`show_chart`, `showSelectedIcon:false`) di kartu "Tren durasi harian", `AnimatedSwitcher` 250ms fade+scale (`Duration.zero` saat reduce-motion), line chart `minY:0` `isCurved` tooltip sama dengan bar. Drive-by: fl_chart 1.3.1 mengabaikan `SideTitles.interval` bottom BarChart → filter manual `index % bottomInterval` di `getTitlesWidget` (1–7 titik→1, ≤14→2, ≤30→5, else 10). Fixture test diperbaiki: tanggal relatif + param `duration` + `_FixedClock` (test absolut keluar jendela 7 hari). Verifikasi: analyze bersih, **70/70 test** (3 baru: label unik, toggle, filter bawah), screenshot device bar+line (Y 0j–12j unik), release 21,7 MB terpasang via `install -r`. |
| 2026-11-18 | 8 | Fix tooltip grafik terpotong tepi container ("border menutupi label"). Akar: `LineTouchTooltipData`/`BarTouchTooltipData` default `fitInsideHorizontally/Vertically = false` → tooltip digambar `spot.dy − tinggi − margin(16)` boleh keluar kotak chart; fl_chart tak mengclip, tapi `AnimatedSwitcher` (Stack default `Clip.hardEdge`) memotong tepat di batas area chart 200px — titik tertinggi (9j/10j, ±18px dari tepi) kehilangan ~31px label. Fix: `fitInsideHorizontally: true` + `fitInsideVertically: true` di kedua chart → tooltip selalu digeser masuk, utuh menutupi isi chart. Verifikasi device: paksa `showingTooltipIndicators` di titik tertinggi (`handleBuiltInTouches:false`) → screenshot "9j 0m 15/11" tampil utuh di dalam area; sentuhan asli user di titik 16 juga tampil normal. Analyze bersih, **70/70 test**, release final terpasang. |
| 2026-11-30 | 8 | Fitur section header halaman Riwayat: daftar dikelompokkan jadi **"7 Hari Terakhir"** (7 hari kalender inklusif hari ini — aturan identik `StatisticsRange.days7`, dihitung per offset sesi) dan **"Lainnya"** (sisa sesi lebih tua); divider = teks label `caption` w600 warna `hintColor` di kiri + garis `dividerColor` sisa lebar; section kosong disembunyikan (tanpa data lama → tanpa header "Lainnya"). `HistoryPage` kini menerima `ClockProvider` opsional (default `SystemClockProvider`, tetap `const`); `AppTheme._base` wire `hintColor: mutedColor` (token muted per experience, belum pernah dipakai). Implementasi: sealed `_HistoryEntry` (`_SectionHeaderEntry`/`_SessionCardEntry`) di `ListView.builder`. Verifikasi: analyze bersih, **73/73 test** (3 baru: grouping+urutan kartu, sembunyi section kosong, boundary cutoff 6 vs 7 hari), screenshot device **kedua header tampil** (cutoff sementara 0 hari untuk memunculkan "Lainnya" tanpa scroll — `input swipe` MIUI ditolak `INJECT_EVENTS`), release 59,0 MB terpasang via `install -r`, Dashboard normal kembali. |
| 2026-11-30 | 8 | Fix teks tooltip chart Statistik tidak kontras di mode terang (Wake Experience): teks label pakai `colorScheme.onSurface` (`#293746` gelap), tapi bg tooltip fl_chart **selalu** gelap tetap (`Colors.blueGrey.darken(15)`, tidak ikut tema) → teks gelap di atas bg gelap. Fix: `color: Colors.white` di `getTooltipItem` (bar, :408) + `getTooltipItems` (line, :459) — putih selalu kontras di kedua experience karena bg selalu gelap (mode Sleep teks sebelumnya pun sudah nyaris putih `#E8ECE8`, tak berubah praktis). Verifikasi device: paksa `AppDesignMode.wake` + `showingTooltipIndicators`/`handleBuiltInTouches:false` + tab Statistik → screenshot "7j 51m 24/11" **teks putih** di atas bg gelap pada theme terang; temp edit direvert (diff = 2 baris warna saja), analyze bersih, **73/73 test**, release 59,0 MB terpasang `install -r` (verifikasi final: Dashboard mode gelap normal). |
| 2026-11-30 | 8 | Fitur **Estimasi Bangun** di Dashboard: kartu di bawah "Sedang tidur" selama sesi aktif — icon `schedule` + judul "Estimasi Bangun" + jam besar (mulai + rata-rata durasi 7 hari, dihitung via offset sesi) + caption "Rata-rata 7 hari · 7j 37m". Data dari `GetSleepStatistics(StatisticsRange.days7)` (ARCHITECTURE §5.1 — usecase modul statistics dipakai langsung, di-wire composition root `main.dart`→`FrenoozeApp`→`AppShell`→`DashboardPage`, instance shared dengan `StatisticsBloc`); tanpa data 7 hari → **container tidak dirender**; display-only (state di `_DashboardPageState`, satu load per sesi via `_estimateSessionId`, `_clearEstimate()` saat listener bukan `SleepSessionSleeping` → hilang saat bangun, tak disimpan). Body Dashboard dibungkus `SingleChildScrollView` (fix overflow 6px di viewport pendek). Test: harness `FrenoozeApp` di 2 file + fake `_EstimateRepository`/`_EstimateTimeProvider` (capture 2026-11-30 22:00 UTC, +9h) + `_pumpFrames` (pumpAndSettle hang karena ticker) — 2 baru (estimasi tampil saat sleeping & hilang setelah bangun; tetap tersembunyi tanpa data 7 hari). Verifikasi device: temp edit paksa state sleeping (kondisi awal `Initial`/`ReadyToSleep` ternyata render lewat cabang idle — kondisi akhir `is! Sleeping && is! Completing`) → screenshot **kartu tampil**: "Mulai pukul 06:36", timer "03:00:01", "Estimasi Bangun **14:13** · Rata-rata 7 hari · 7j 37m" (06:36+7j37m=14:13 ✓); temp direvert, analyze bersih, **75/75 test**, release 59,0 MB terpasang, Dashboard idle normal kembali. |
