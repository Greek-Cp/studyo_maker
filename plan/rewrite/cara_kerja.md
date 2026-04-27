Saya ingin kamu me-rewrite sistem timeline dan property animation editor di project Flutter ini dari nol, tetapi TETAP menggunakan canvas/editor interaction system yang sudah ada. Jangan rewrite canvas engine. Fokus hanya pada animation editor, timeline, property tracks, keyframe engine, playback, dan sinkronisasi dengan canvas.

Tujuan utama:
- Hapus implementasi timeline/property animation yang sekarang jika memang arsitekturnya buruk atau sulit dikembangkan.
- Bangun ulang sistem animation editor yang lebih rapi, scalable, dan mudah dipakai, dengan mekanisme mirip Lottie Creator / Rive / After Effects.
- Canvas tetap menjadi surface untuk preview dan direct manipulation.
- Timeline/keyframe data harus menjadi source of truth animasi.
- Canvas hanya menampilkan hasil evaluasi scene pada current frame.
- Inspector hanya mengedit nilai property pada current frame.
- Timeline mengatur waktu, keyframe, playback, dan struktur track.

Batas scope:
- Jangan rewrite canvas system yang sekarang.
- Gunakan sistem canvas/editor interaction yang sudah ada untuk selection, transform, hit test, drag, resize, rotate, viewport, dan preview surface.
- Yang direwrite adalah:
  - property animation model
  - timeline model
  - keyframe model
  - playback/evaluation engine
  - timeline UI
  - inspector animation editor
  - sinkronisasi canvas <-> inspector <-> timeline

Konsep yang ingin saya implementasikan:
Ada scene yang berisi layer/object/group/path. Setiap item bisa punya property animatable seperti:
- position
- scale
- rotation
- opacity
- skew
- skewDirection
- anchor/origin
- color
- path jika nanti diperlukan

Setiap property punya track keyframe sendiri. Jangan simpan satu keyframe besar untuk semua property. Saya ingin model profesional: per-property keyframe.

Contoh:
object tail:
- Position:
  - frame 0 = Offset(100, 200)
  - frame 60 = Offset(130, 220)
- Rotation:
  - frame 0 = 0
  - frame 120 = 35
- Scale:
  - frame 0 = 1.0
  - frame 90 = 1.2

Yang ingin saya capai:
1. Timeline baru dari nol
2. Property track system baru dari nol
3. Keyframe engine baru dari nol
4. Playback engine baru dari nol
5. Inspector animation editor yang lebih enak dipakai
6. Timeline UI yang lebih jelas, hierarkis, dan mudah dibaca
7. Semua itu tetap terhubung ke canvas system yang sekarang

Arsitektur yang saya inginkan:

1. Scene / Composition
- durationSeconds
- fps
- currentFrame
- totalFrames
- list of layers

2. Layer / Object / Group / Path
- id
- name
- type
- startFrame
- endFrame
- local transform default
- animated properties
- optional children jika hierarchical

3. AnimatedProperty
- propertyType
- defaultValue
- keyframes
- enabled / visible in timeline

4. Keyframe
- frame
- value
- easing
- interpolationType

5. Timeline state
- selectedLayerId
- selectedTrackId
- selectedKeyframeId
- currentFrame
- autoKeyframeEnabled
- playback state
- loop enabled

Prinsip desain yang wajib:
- Timeline/keyframe data adalah source of truth animasi.
- Canvas tidak menyimpan animasi sebagai source utama.
- Canvas hanya menampilkan hasil evaluasi pada current frame.
- Saat user mengubah property dari canvas atau inspector pada current frame, sistem harus update/upsert keyframe pada property terkait jika auto-keyframe aktif.
- Transform parent-child harus tetap benar bila ada hierarchy layer/group/path.
- Arsitektur harus scalable untuk SVG parts/group/path, bukan hanya layer datar.

Fitur yang harus dibuat:

1. Timeline baru
- Ada ruler waktu
- Ada playhead/current frame
- Ada play/pause/stop
- Ada go to start / go to end
- Ada layer rows
- Ada property rows di bawah layer
- Ada expand/collapse layer untuk melihat property tracks
- Ada marker keyframe yang jelas
- Keyframe bisa di-drag horizontal untuk mengubah frame
- Saat scrub playhead, canvas langsung update

2. Property animation tracks
- Setiap property punya track sendiri
- Minimal support:
  - position
  - scale
  - rotation
  - opacity
  - anchor
- Siapkan arsitektur agar skew/color/path bisa ditambah nanti
- Timeline hanya menampilkan property yang aktif / dianimasikan / dipin

3. Auto-keyframe
- Jika user berada di current frame tertentu lalu mengubah nilai property:
  - bila auto-keyframe ON: buat atau update keyframe di frame itu
  - bila auto-keyframe OFF: ubah nilai static/default atau selected keyframe saja
- Jika property belum punya keyframe awal, sistem boleh otomatis membuat keyframe awal di frame 0 menggunakan default value
- Jika di frame itu sudah ada keyframe, update value-nya

4. Interpolation engine
- Evaluasi nilai property pada current frame
- Jika frame tepat di keyframe, pakai nilai keyframe
- Jika frame berada di antara dua keyframe, lakukan interpolation
- Minimal support:
  - linear
  - hold
  - easeInOut
- Struktur harus siap untuk:
  - easeIn
  - easeOut
  - bezier/custom easing nanti

5. Playback engine
- Gunakan Ticker / AnimationController / scheduler yang cocok
- Saat play:
  - currentFrame bertambah sesuai fps
  - scene dievaluate setiap tick
  - canvas rebuild sesuai hasil evaluasi
- Saat mencapai end:
  - stop atau loop sesuai pengaturan
- Preview di canvas harus benar-benar membaca hasil evaluasi timeline, bukan bypass

6. Inspector animation editor
- Saat layer/object dipilih:
  - tampilkan animated properties yang relevan
  - tampil nilai di current frame
  - tampil tombol keyframe/diamond
  - user bisa add/remove keyframe
  - user bisa edit numeric value
  - user bisa lihat apakah property sudah animated
- Harus ada toggle auto-keyframe
- Harus ada cara memilih property track yang sedang diedit
- UI harus lebih sederhana dan mudah discan daripada sistem sekarang

7. Integrasi canvas dengan timeline
- Saat user drag object di canvas di frame tertentu:
  - position track diupdate/upsert
- Saat user rotate object di canvas:
  - rotation track diupdate/upsert
- Saat user scale object di canvas:
  - scale track diupdate/upsert
- Jika object punya anchor/origin, transform harus mempertimbangkannya
- Canvas selection tetap memakai sistem existing, tapi perubahan nilainya harus masuk ke sistem timeline baru

8. Layer duration / in-out range
- Layer punya startFrame dan endFrame
- Jika current frame di luar range layer, layer tidak aktif / tidak tampil
- Ini beda dari keyframe property
- Timeline harus bisa merepresentasikan layer duration bar secara jelas

UI/UX yang saya inginkan:
- Timeline lebih mirip editor animasi profesional, bukan sekadar list bar biasa
- Struktur:
  - Scene
  - Layer
  - Property tracks
  - optional group/path jika sudah feasible
- Keyframe marker harus terlihat jelas
- Layer rows dan property rows harus punya hierarki visual yang jelas
- Inspector dan timeline harus sinkron
- Selected track dan selected keyframe harus punya state visual yang jelas
- Playhead harus jelas
- User flow harus nyaman:
  - pilih object di canvas
  - lihat layer/property di inspector
  - pindah playhead
  - ubah nilai
  - keyframe otomatis tercipta
  - timeline langsung memperlihatkan perubahan
  - play preview berjalan benar

Yang perlu kamu audit dulu:
- source of truth current animation/timeline sekarang ada di mana
- bagian mana dari timeline/property editor existing yang harus dibuang total
- cara menghubungkan engine timeline baru ke canvas system existing
- bagaimana menjaga undo/redo tetap benar
- bagaimana menjaga selection existing tetap dipakai
- bagaimana meminimalkan regression ke canvas/editor flow yang sekarang

Yang saya ingin kamu hasilkan:
1. Audit singkat masalah arsitektur timeline/property system lama
2. Rencana rewrite timeline/property animation system
3. Implementasi model baru untuk scene/layer/property/keyframe
4. Implementasi playback/evaluation engine
5. Implementasi timeline UI baru
6. Implementasi inspector animation editor baru
7. Integrasi canvas existing ke sistem animation baru
8. Update test yang relevan

Acceptance criteria:
- Canvas system existing tetap dipakai
- Timeline/property system lama diganti dengan sistem baru yang lebih rapi
- Timeline baru punya playhead, playback, layer rows, property rows, keyframe markers
- Keyframe per property benar-benar bekerja
- Auto-keyframe bekerja
- Mengubah property di canvas pada current frame membuat/update keyframe yang benar
- Playback membaca hasil evaluasi timeline, bukan nilai static
- Inspector, timeline, dan canvas sinkron
- Undo/redo tetap benar
- Struktur kode lebih modular dan scalable

Validation yang wajib dijalankan:
- dart format pada file yang diubah
- flutter analyze
- flutter test

Di akhir kerja, jelaskan:
1. apa yang dibuang dari sistem lama
2. apa yang direwrite
3. file yang diubah
4. perilaku baru yang sekarang bekerja
5. validasi yang dijalankan
6. limitation yang masih tersisa