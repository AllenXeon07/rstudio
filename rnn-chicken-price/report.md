# Prediksi harga ayam bulanan dengan RNN

Aku menjalankan ulang contoh RNN dari Bab 3 Lewis (2017), lalu membandingkan 24 konfigurasi. C24 terpilih dari validasi dengan MAPE 6,852%. Pada enam bulan uji, MAPE model ini 0,807%. MAPE terkecil pada periode itu adalah 0,286%, dari **Harga bulan sebelumnya**.

## Data dan cara menjalankan

Aku memakai data `astsa::chicken`, yaitu harga bulanan ayam utuh di Georgia docks dalam **sen AS per pon**. Seri resmi berisi 180 observasi dari Agustus 2001 sampai Juli 2016. Narasi buku menyebut Desember 2015 dan tabelnya memuat Februari–Juli 2016. Aku memakai indeks seri untuk menetapkan tanggal. [Dokumentasi data](https://cran.r-project.org/web/packages/astsa/refman/astsa.html#chicken)

Acuan kode adalah N. D. Lewis (2017), *Neural Networks for Time Series Forecasting with R*, Bab 3, bagian “Example - Forecasting the Whole Bird Spot Price of Chicken”, hlm. 75–91.

Empat lag harga menjadi input model. Misalnya, prediksi Februari menggunakan harga Januari sampai Oktober. Setelah empat bulan pertama terbuang karena lag belum lengkap, ada 176 baris. Baris 1–170 dipakai untuk pengembangan, dan baris 171–176 untuk evaluasi Februari–Juli 2016.

![Seri harga historis dan akhir data pengembangan](results/chicken_price_history.png)

Jalankan dari root `rstudio/` dengan PowerShell. Setelah mengambil repo di komputer lain, pulihkan library proyek dengan `Rscript -e 'renv::restore()'`.

```powershell
Rscript .\rnn-chicken-price\run.R --smoke
Rscript .\rnn-chicken-price\run.R --full
```

## Reproduksi contoh buku

Model 1 punya tiga node dalam satu hidden layer. Model 2 memakai dua hidden layer dengan tiga dan dua node. Untuk contoh one-step, aku melatih ulang jaringan dua node pada setiap bulan. Ketiganya mengikuti konfigurasi buku dengan learning rate 0,05, 500 epoch, aktivasi `logistic`, dan seed 2018.

Aku mengikuti cara buku menghitung min-max scaling dari seluruh seri untuk reproduksi ini. Karena skala itu ikut melihat periode uji, angka di bagian ini berfungsi untuk mengecek alur dan selisih terhadap buku. Untuk Model 1 dan Model 2, input prediksi dimulai dari blok uji. Untuk model yang di-fit ulang, fungsi prediksi menerima satu baris lag setiap kali. Versi paket yang dipakai adalah `rnn` 1.9.1, sementara buku mencatat versi 0.8.0. [Paket rnn](https://cran.r-project.org/web/packages/rnn/index.html)

Keenam harga aktual cocok dengan tabel buku hingga dua angka desimal.

| Model | Buku | Reproduksi |
| --- | --- | --- |
| Model 1 | 0,97937 | 0,97937 |
| Model 2 | 0,98555 | 0,98555 |

| Model | MAPE dari tabel buku | MAPE hasil reproduksi | Selisih prediksi maksimum (sen AS per pon) |
| --- | --- | --- | --- |
| Model 1 | 2,408% | 2,409% | 0,003 |
| Model 2 | 1,571% | 1,571% | 0,004 |
| RNN fit ulang tiap bulan | 0,442% | 0,441% | 0,005 |

MAPE referensi dihitung dari prediksi yang sudah dibulatkan di tabel buku. MAPE hasil reproduksi memakai presisi penuh. [Perbandingan nilai per bulan](results/book_comparison.csv)

![Loss training per epoch](results/book_training_loss.png)

![Aktual dan fitted Model 1 pada data latih](results/book_training_fitted.png)

## Eksperimen hyperparameter dan activation function

Aku mencoba dua arsitektur (3 node dan 3+2 node), learning rate 0,01 dan 0,05, serta 250 dan 500 epoch. Fungsi aktivasi yang diuji adalah `logistic`, `tanh`, dan `Gompertz`. Paket menerapkan pilihan itu pada hidden layer dan output. [Dokumentasi trainr](https://cran.r-project.org/web/packages/rnn/refman/rnn.html#trainr)

Untuk setiap konfigurasi, aku pakai tiga fold berurutan dan seed 2018, 2019, serta 2020. Periode validasi per fold masing-masing Agustus 2014–Januari 2015, Februari–Juli 2015, dan Agustus 2015–Januari 2016. Skala harga dihitung dari data latih di tiap fold. Aku memilih konfigurasi berdasarkan rata-rata MAPE validasi dan menyimpan pilihan itu sebelum menghitung MAPE uji.

Ada **162 dari 216 fit validasi** dengan hasil berhingga. Konfigurasi terpilih **C24** memakai hidden layer **3+2**, learning rate **0,05**, **500 epoch**, dan **Gompertz**. Simpangan baku MAPE dari sembilan fit adalah **3,193%**.

| Aktivasi | Fit valid | Konfigurasi dengan 9 fit valid |
| --- | --- | --- |
| logistic | 72/72 | 8/8 |
| tanh | 18/72 | 0/8 |
| Gompertz | 72/72 | 8/8 |

Pesan error dari fit yang gagal adalah `missing value where TRUE/FALSE needed`. Rincian per konfigurasi, fold, dan seed ada di [hasil fit validasi](results/validation_trials.csv).
Hanya konfigurasi dengan sembilan fit berhingga yang ikut pemeringkatan MAPE.

Pada `rnn` 1.9.1, pilihan aktivasi dipakai saat forward pass. Backpropagation untuk vanilla RNN memakai fungsi turunan logistik `x * (1 - x)` pada hidden layer dan output. Karena itu, hasil perbandingan berlaku untuk cara paket ini menjalankan pilihan aktivasi tersebut. [Kode backpropagation](https://raw.githubusercontent.com/bquast/rnn/master/R/backprop_r.R) · [Kode fungsi turunan](https://raw.githubusercontent.com/bquast/sigmoid/master/R/sigmoid.R)

Untuk melihat pengaruh aktivasi, tabel ini memakai arsitektur, learning rate, dan jumlah epoch yang sama dengan konfigurasi terpilih.

| Aktivasi | MAPE validasi rata-rata |
| --- | --- |
| logistic | 7,010% |
| tanh | Fit tidak lengkap |
| Gompertz | 6,852% |

Untuk hyperparameter, aku bandingkan konfigurasi terpilih dengan tiga konfigurasi yang masing-masing berbeda pada satu pengaturan saja.

| Perbandingan | ID | Hidden layer | Learning rate | Epoch | MAPE validasi |
| --- | --- | --- | --- | --- | --- |
| Terpilih | C24 | 3+2 | 0,05 | 500 | 6,852% |
| Ganti hidden layer | C23 | 3 | 0,05 | 500 | 7,163% |
| Ganti learning rate | C22 | 3+2 | 0,01 | 500 | 20,173% |
| Ganti jumlah epoch | C20 | 3+2 | 0,05 | 250 | 8,756% |

![Perbandingan MAPE validasi menurut konfigurasi dan aktivasi](results/validation_mape.png)

![Arsitektur Model 1, Model 2, dan RNN hasil tuning](results/rnn_architecture.png)

## Hasil uji Februari–Juli 2016

Setiap prediksi menggunakan informasi yang tersedia sebelum bulan target. Contohnya, harga Februari masuk sebagai lag untuk Maret setelah harga Februari diketahui. Aku memasukkan urutan lag dari awal seri sampai bulan target agar jaringan membentuk state dari riwayat yang tersedia. Model dengan bobot tetap memakai scaler dari 170 baris pengembangan. RNN dua node menghitung kembali bobot dan scaler setelah tiap bulan tersedia. Pembanding sederhana memakai harga aktual bulan sebelumnya sebagai prediksi.

Setelah prediksi dikembalikan ke skala harga asli, aku menghitung APE sebagai selisih absolut terhadap aktual dibagi aktual, dikali 100. MAPE adalah rata-rata APE dari enam bulan uji. Contohnya, harga aktual 100 dengan prediksi 90 punya APE 10%.

| Model | MAPE uji | Bulan |
| --- | --- | --- |
| Harga bulan sebelumnya | 0,286% | 6 |
| RNN hasil tuning | 0,807% | 6 |
| Model 2 | 1,278% | 6 |
| RNN fit ulang tiap bulan | 2,618% | 6 |
| Model 1 | 3,049% | 6 |

MAPE RNN hasil tuning 0,520 poin persentase lebih besar dari pembanding harga bulan sebelumnya.
Enam bulan ini memberi gambaran hasil pada periode yang diuji. Hasilnya juga bergantung pada tersedianya harga aktual bulan sebelumnya dan rentang harga pada data latih.

![Harga aktual melawan prediksi satu bulan ke depan](results/test_actual_vs_forecast.png)

**Prediksi bulanan RNN hasil tuning**

| Bulan | Aktual | Prediksi | APE |
| --- | --- | --- | --- |
| 2016-02 | 112,10 | 111,03 | 0,951% |
| 2016-03 | 111,56 | 110,94 | 0,555% |
| 2016-04 | 111,55 | 110,86 | 0,622% |
| 2016-05 | 111,98 | 110,78 | 1,071% |
| 2016-06 | 111,84 | 110,75 | 0,977% |
| 2016-07 | 111,46 | 110,72 | 0,665% |

Tabel lengkap bisa dicek dari [prediksi dan APE tiap metode](results/test_predictions.csv), [ringkasan MAPE](results/test_mape.csv), [hasil 216 fit](results/validation_trials.csv), [pemeringkatan](results/validation_ranking.csv), dan [konfigurasi terpilih](results/selected_config.csv). [Informasi sesi R](results/session-info.txt)
