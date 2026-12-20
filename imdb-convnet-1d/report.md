# Klasifikasi sentimen IMDB dengan convnet 1D

Aku menjalankan ulang contoh convnet 1D dari Listing 6.45–6.46, lalu membandingkannya dengan LSTM. Dua klaim buku yang diuji:

| Klaim buku | Hasil di percobaan ini |
| --- | --- |
| Akurasi convnet sedikit di bawah LSTM | **Sejalan.** Akurasi test convnet 83,73–85,55%, LSTM 87,45% |
| Convnet lebih cepat di CPU dan GPU | **Di GPU sejalan, asalkan XLA dimatikan.** Median waktu convnet 2,2 detik per epoch, LSTM 4,7 detik. Dengan pengaturan bawaan Keras 3 (XLA aktif), convnet justru lebih lambat, yaitu 15,3 detik. CPU tidak diuji |

Acuan: Chollet & Allaire, *Deep Learning with R* (MEAP V01), subbab 6.4.3.

## Data

Data IMDB berisi 50.000 ulasan film berlabel positif atau negatif. Setiap kata sudah diubah menjadi angka.

| Data | Ulasan | Positif | Median panjang | Lebih dari 500 kata |
| --- | --- | --- | --- | --- |
| Training | 25.000 | 50% | 178 kata | 8,4% |
| Test | 25.000 | 50% | 174 kata | 7,7% |

Hanya 10.000 kata tersering yang dipakai. Semua ulasan dibuat sepanjang 500 kata: yang pendek ditambah angka 0 di depan, yang panjang diambil 500 kata terakhirnya. Karena jumlah positif dan negatif seimbang, menebak asal akan menghasilkan akurasi sekitar 50%.

## Model

| Model | Isi | Learning rate |
| --- | --- | --- |
| Convnet (kode buku) | Persis Listing 6.46, lapisan terakhir tanpa sigmoid | 0,0001 |
| Convnet + sigmoid | Sama, tetapi output berupa probabilitas 0–1 | 0,0001 |
| LSTM | Satu lapisan LSTM 32 unit, output sigmoid | 0,001 |

Convnet membaca ulasan dengan jendela 7 kata yang digeser dari awal sampai akhir. Panjang urutannya menyusut dari 500 menjadi 494, lalu 98 setelah pooling, lalu 92. Global max pooling kemudian mengambil sinyal terkuat dari setiap filter, misalnya jejak frasa yang sangat positif.

![Arsitektur model](results/architecture.png)

Dua argumen di buku diganti karena tidak diterima Keras 3: `lr` menjadi `learning_rate`, dan `input_length` diganti `input_shape` di awal model. Susunan lapisannya tetap sama. Konfigurasi LSTM adalah pilihanku, karena subbab ini tidak memuat kode LSTM pembandingnya.

## Cara pengujian

1. Setiap model dilatih 10 epoch dengan batch 128, dan 20% data training dipakai sebagai validation.
2. Setiap model diulang dengan seed 2018, 2019, dan 2020, karena hasilnya bisa berubah tergantung bobot awal.
3. Jumlah epoch dipilih dari rata-rata loss validation terkecil.
4. Model dilatih ulang dengan seluruh 25.000 data training, lalu dinilai dengan data test. Kedua convnet juga dinilai pada 8 epoch, sesuai saran buku.

## Hasil training dan validation

![Kurva training dan validation](results/training_curves.png)

| Model | Epoch terpilih | Akurasi validation | Loss validation |
| --- | --- | --- | --- |
| Convnet (kode buku) | 6 | 83,03% | 0,442 |
| Convnet + sigmoid | 10 | 83,81% | 0,378 |
| LSTM | 5 | 87,53% | 0,317 |

- **Convnet (kode buku)** mulai overfitting setelah epoch 6: loss training terus turun, tetapi loss validation naik.
- **Convnet + sigmoid** belum mencapai titik terbaiknya. Loss validation masih turun di epoch 10, yaitu batas percobaan ini.
- **LSTM** lebih cepat mencapai titik terbaik. Salah satu kemungkinan sebabnya adalah learning rate-nya 10 kali lebih besar, jadi jumlah epoch tidak bisa dipakai untuk membandingkan arsitektur.

### Perbedaan dengan Figure 6.23

Bentuk kurva loss mirip dengan buku. Kurva akurasinya berbeda: di buku akurasi turun setelah sekitar epoch 7, sedangkan di sini terus naik pada ketiga seed.

Penyebab yang paling mungkin adalah gabungan dua hal:

1. **Output model buku tidak dibatasi 0–1.** Setelah 10 epoch, sekitar 26% output validation berada di bawah 0 dan 17–20% di atas 1. Nilai tertingginya 2,16.
2. **Cara Keras menghitung akurasi berubah.** Keras lama [membulatkan output](https://github.com/keras-team/keras/blob/2.0.9/keras/metrics.py#L20-L21), sehingga 1,6 menjadi 2 dan dianggap salah walaupun labelnya 1. Keras 3 [memakai batas 0,5](https://github.com/keras-team/keras/blob/v3.15.1/keras/src/metrics/accuracy_metrics.py#L63-L69), sehingga 1,6 dianggap positif dan benar.

Penjelasan ini berasal dari kode Keras dan data output di atas. Aku belum membuktikannya dengan menjalankan versi Keras lama.

## Hasil akhir pada data test

| Model | Epoch | Akurasi test | Simpangan baku | Loss test |
| --- | --- | --- | --- | --- |
| **LSTM** | **5 (terpilih)** | **87,45%** | 0,74 | 0,306 |
| Convnet (kode buku) | 8 (saran buku) | 85,55% | 0,29 | 0,434 |
| Convnet + sigmoid | 10 (terpilih) | 85,17% | 0,09 | 0,340 |
| Convnet (kode buku) | 6 (terpilih) | 84,26% | 0,37 | 0,421 |
| Convnet + sigmoid | 8 (saran buku) | 83,73% | 0,34 | 0,373 |

Angka di tabel adalah rata-rata 3 seed. Simpangan baku ditulis dalam poin persentase.

- **LSTM unggul 1,9–3,7 poin** atas semua versi convnet. Seed LSTM terendah (86,89%) masih di atas seed convnet tertinggi (85,75%).
- **Sigmoid tidak otomatis menaikkan akurasi.** Pada 8 epoch, versi sigmoid justru lebih rendah karena belajarnya lebih lambat. Manfaat yang jelas adalah output selalu bisa dibaca sebagai probabilitas, dan loss test-nya lebih kecil.

## Kecepatan

Kecepatan diukur dua kali. Percobaan utama memakai pengaturan bawaan Keras 3, lalu ada tes tambahan karena waktu convnet di percobaan utama tidak stabil.

### Percobaan utama

![Akurasi dan kecepatan](results/comparison.png)

Grafik memakai rata-rata dari median tiap seed, sedangkan tabel memakai median semua epoch. Karena itu angka tengahnya berbeda. Epoch pertama tidak dihitung karena berisi waktu persiapan.

| Model | Median detik per epoch | Tercepat | Terlama |
| --- | --- | --- | --- |
| Convnet (kode buku) | 13,5 | 2,8 | 28,9 |
| Convnet + sigmoid | 6,2 | 4,6 | 29,8 |
| LSTM | 4,0 | 3,7 | 4,6 |

Waktu LSTM stabil, sedangkan waktu convnet bisa berbeda sampai 10 kali lipat untuk model yang sama. Dugaannya adalah XLA, yaitu compiler yang menyusun ulang operasi supaya cocok dengan GPU. Keras 3 memakainya otomatis untuk convnet. LSTM di GPU memakai cuDNN (kode LSTM siap pakai dari NVIDIA), dan [XLA dimatikan](https://github.com/keras-team/keras/blob/v3.15.1/keras/src/layers/rnn/lstm.py#L561-L568).

### Tes dengan dan tanpa XLA

Convnet kode buku dilatih dengan XLA aktif dan XLA mati (`jit_compile = FALSE`), lalu dibandingkan dengan LSTM. Setiap versi dilatih 5 epoch dalam 3 putaran. Urutannya digeser tiap putaran supaya server yang sedang lambat tidak merugikan satu model saja.

![Waktu training dengan dan tanpa XLA](results-timing/timing.png)

| Model | Median detik per epoch | Tercepat | Terlama | Rata-rata epoch pertama |
| --- | --- | --- | --- | --- |
| **Convnet, XLA mati** | **2,2** | 2,2 | 3,0 | 6,0 |
| LSTM | 4,7 | 4,2 | 5,9 | 5,8 |
| Convnet, XLA aktif | 15,3 | 4,0 | 27,6 | 39,1 |

- **Tanpa XLA, convnet sekitar 2 kali lebih cepat dari LSTM.** Epoch convnet terlama (3,0 detik) masih lebih singkat dari epoch LSTM tercepat (4,2 detik).
- **Dengan XLA, waktu convnet kembali lambat dan naik-turun** di ketiga putaran, seperti di percobaan utama. Jadi perlambatan itu berkaitan dengan XLA. Kenapa XLA lambat di sesi Colab ini belum diketahui.

## Kesimpulan

1. Convnet 1D sederhana bisa mengenali sentimen dengan akurasi sekitar 84–86%, jauh di atas tebakan asal.
2. LSTM tetap lebih akurat sekitar 2–4 poin, sejalan dengan buku.
3. Di GPU, convnet sekitar 2 kali lebih cepat per epoch dari LSTM kalau XLA dimatikan, sejalan dengan buku. Dengan pengaturan bawaan Keras 3, convnet justru lebih lambat. Ini sesuai dengan catatan buku bahwa besar percepatannya bergantung pada konfigurasi.

## Batasan

- Akurasi diukur dengan 3 seed dalam satu sesi Colab. Tes XLA dijalankan di sesi terpisah.
- Akurasi convnet berasal dari training dengan XLA aktif. Versi tanpa XLA hanya diukur waktunya.
- Kecepatan di CPU tidak diuji.
- Learning rate convnet dan LSTM berbeda, dan hyperparameter keduanya tidak dicari secara khusus.
- Convnet + sigmoid mungkin masih membaik kalau dilatih lebih dari 10 epoch.

## Cara menjalankan

Buka [imdb_convnet_1d.ipynb](imdb_convnet_1d.ipynb) di Google Colab, pilih runtime **R** dan **T4 GPU**, lalu klik **Run all**. Caranya sama untuk tes XLA di [timing_xla.ipynb](timing_xla.ipynb). Percobaan utama memakai Tesla T4, R 4.6.2, `keras3` 1.5.1, Keras 3.15.1, dan TensorFlow 2.22.0.

Data lengkap: [riwayat training](results/training_history.csv), [epoch terpilih](results/selected_epochs.csv), [hasil test tiap seed](results/test_results.csv), [ringkasan test](results/test_summary.csv), [rentang output](results/raw_outputs.csv), dan [informasi sesi](results/session-info.txt). Untuk tes XLA: [waktu tiap epoch](results-timing/timing.csv) dan [ringkasannya](results-timing/timing_summary.csv). Kedua file ini disalin dari output notebook, jadi waktu tiap epoch hanya punya satu angka desimal.
