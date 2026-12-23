# Prakiraan suhu Jena dengan Conv1D dan recurrent network

Pada percobaan ini, **LSTM 64 unit menghasilkan MAE test 2,45 °C**, dibandingkan **2,59 °C** untuk baseline persistence, atau sekitar **5,4% lebih rendah**. Model dipilih berdasarkan validation, lalu dilatih ulang dan diuji pada seluruh jendela test yang memenuhi syarat. Hasil model adalah rata-rata tiga seed.

Pola utamanya sejalan dengan studi kasus Jena pada materi: Conv1D→GRU lebih baik daripada Conv1D murni, sedangkan GRU teregulasi lebih baik daripada gabungan tersebut. Eksplorasi lanjutan membandingkan 18 konfigurasi, lalu lima konfigurasi diuji dengan anggaran yang sama. Bootstrap blok menunjukkan bahwa perbedaan GRU 32 dan LSTM 64 pada test belum jelas. Eksperimen dibatasi tiga atau lima epoch, bukan pencarian hyperparameter menyeluruh.

Acuan: Chollet & Allaire, *Deep Learning with R* (MEAP V01), subbab 6.4.4; [materi yang disediakan](docs/).

## Data dan target

Data Jena Climate 2009–2016 berisi 14 variabel cuaca yang dicatat setiap 10 menit. Input menggunakan seluruh variabel selama sepuluh hari terakhir, disampel setiap 30 menit, sehingga setiap sampel mempunyai 240 timestep. Targetnya adalah suhu **tepat 24 jam setelah observasi terakhir dalam input**.

| Split | Indeks baris | Kegunaan |
| --- | ---: | --- |
| Train | 1–200.000 | Training dan perhitungan normalisasi |
| Validation | 200.001–300.000 | Pemilihan model dan epoch |
| Test | >300.000 | Evaluasi model terpilih |

Seluruh jendela yang memenuhi syarat dalam masing-masing split validation dan test dievaluasi; batch terakhir yang tidak penuh tetap dihitung. Input dan target tiap jendela dibatasi agar tidak menyeberangi batas split. Rata-rata dan simpangan baku dihitung dari train awal saja; untuk suhu nilainya **9,077 °C** dan **8,853 °C**. MAE standar dikalikan 8,853 untuk mengubahnya menjadi °C.

Baseline persistence memprediksi suhu terakhir yang tersedia. Karena horizon tepat 24 jam, itu juga merupakan suhu pada jam yang sama satu hari sebelum target. Baseline `daily` dalam file hasil memakai pengamatan 24 jam sebelum input terakhir, yaitu sekitar **dua hari sebelum target**; ia bukan baseline satu hari sebelum target.

## Model dan cara pengujian

| Model | Susunan utama |
| --- | --- |
| Conv1D buku | Tiga Conv1D kernel 5, dua max pooling, global max pooling, dan output linear |
| GRU teregulasi | GRU 32 unit, dropout 0,1 dan recurrent dropout 0,5 |
| Conv1D→GRU buku | Dua Conv1D kernel 5 dengan max pooling, diikuti GRU 32 unit dengan dropout 0,1 dan recurrent dropout 0,5 |
| LSTM 64 | Satu LSTM 64 unit dengan dropout 0,1 dan output linear |

### Arsitektur lima model terpilih untuk perbandingan test

Diagram berikut dibuat langsung dari checkpoint seed 2018 dengan `keras.utils.plot_model()`. `None` adalah dimensi batch yang dapat berubah; setiap sampel berisi 240 timestep dan 14 fitur, dengan satu output suhu terstandar.

**GRU 32**

![Keras plot_model GRU 32](results-test-shortlist/keras_plot_gru32.png)

**LSTM 64**

![Keras plot_model LSTM 64](results-test-shortlist/keras_plot_lstm64.png)

**GRU 64**

![Keras plot_model GRU 64](results-test-shortlist/keras_plot_gru64.png)

**Conv1D→GRU 32 dengan GELU**

![Keras plot_model Conv1D dan GRU GELU](results-test-shortlist/keras_plot_cnn_gru32_gelu.png)

**Conv1D→GRU buku**

![Keras plot_model Conv1D dan GRU buku](results-test-shortlist/keras_plot_cnn_gru_book.png)

Pada kedua hybrid, panjang sekuens berkurang **240 → 236 → 78 → 74** sebelum masuk GRU. Keduanya memakai dropout input GRU 0,1; versi buku juga memakai recurrent dropout 0,5, sedangkan versi GELU tidak. Diagram dapat dibuat ulang dengan [plot_keras_models.R](plot_keras_models.R), dengan Graphviz dan Python `pydot` terpasang.

Setiap model dilatih dengan seed 2018, 2019 dan 2020, maksimum lima epoch dan 100 batch training per epoch, dengan early stopping patience empat epoch. Loss adalah MAE; optimizer adalah RMSprop. Untuk tiap seed, MAE validation terendah digunakan menghitung rata-rata dan simpangan baku. Model dengan rata-rata terendah dipilih; jumlah epoch final adalah median epoch terbaik dari ketiga seed. LSTM 64 kemudian dilatih ulang pada gabungan train dan validation selama lima epoch dan dinilai pada test untuk setiap seed. Statistik normalisasi tetap memakai train awal.

## Hasil validation

![MAE validation tiap model dan seed](results-tonight/report_validation.png)

| Model | MAE standar, rata-rata ± SD | MAE rata-rata (°C) |
| --- | ---: | ---: |
| **LSTM 64** | **0,2666 ± 0,0018** | **2,36** |
| GRU teregulasi | 0,2696 ± 0,0004 | 2,39 |
| Conv1D→GRU buku | 0,2838 ± 0,0022 | 2,51 |
| Conv1D buku | 0,4101 ± 0,0064 | 3,63 |
| Persistence | 0,2788 | 2,47 |

LSTM 64 dan GRU teregulasi mengungguli persistence pada validation untuk ketiga seed. Conv1D→GRU jauh lebih baik daripada Conv1D murni, tetapi dalam percobaan ini masih sedikit di atas baseline. Global max pooling pada Conv1D murni membuang informasi posisi; ini konsisten dengan penjelasan buku mengenai pentingnya urutan waktu, meskipun percobaan ini sendiri tidak membuktikan penyebabnya.

![Kurva MAE validation per epoch](results-tonight/report_curves.png)

Beberapa seed masih membaik pada epoch kelima. Karena itu batas lima epoch dapat memengaruhi peringkat. MAE pada tabel adalah minimum validation masing-masing seed, sehingga mengandung optimisme akibat pemilihan epoch.

## Hasil test model terpilih

![Perbandingan hasil test LSTM dan persistence](results-tonight/report_test.png)

| Model | MAE standar, rata-rata ± SD | MAE (°C), rata-rata ± SD |
| --- | ---: | ---: |
| **LSTM 64, lima epoch** | **0,2769 ± 0,0012** | **2,45 ± 0,01** |
| Persistence | 0,2927 | 2,59 |
| `daily` (dua hari sebelum target) | 0,3887 | 3,44 |

MAE standar LSTM untuk seed 2018, 2019 dan 2020 berturut-turut adalah 0,2770, 0,2756 dan 0,2779. Rata-rata LSTM lebih rendah sekitar **0,14 °C** atau **5,4%** dibanding persistence pada target test yang sama. Simpangan baku menunjukkan variasi antar-seed, bukan ketidakpastian akibat perubahan musim atau periode.

## Perbandingan dengan buku

| Temuan buku | Hasil di sini |
| --- | --- |
| Conv1D sederhana memperoleh validation MAE di kisaran 0,40-an dan tidak mengalahkan baseline | **Sejalan:** Conv1D 0,410, lebih buruk daripada persistence 0,279. |
| Conv1D sebagai pra-pemrosesan GRU memperbaiki hasil dibanding Conv1D murni | **Sejalan:** hybrid 0,284, dibanding Conv1D 0,410. |
| Hybrid tidak sebaik GRU teregulasi | **Sejalan untuk konfigurasi ini:** GRU 0,270 dibanding hybrid 0,284. |
| Hybrid jauh lebih cepat daripada GRU teregulasi | **Belum dapat disimpulkan:** waktu di sini berasal dari training dan evaluasi penuh di satu sesi dengan beban CPU yang berubah, bukan benchmark terkontrol. |

Ini bukan reproduksi persis seluruh eksperimen buku: anggaran training, lingkungan, dan evaluasi berbeda. Hybrid mengikuti susunan dan dropout Listing 6.49; pembanding GRU di sini memakai 32 unit serta dropout 0,1 dan recurrent dropout 0,5. Hasil LSTM adalah tambahan di luar perbandingan utama pada cuplikan tersebut.

## Eksplorasi 18 konfigurasi

Run lanjutan memakai horizon 24 jam yang sama, seluruh jendela validation yang memenuhi syarat, tiga seed, maksimum **tiga epoch** dan 100 batch training per epoch. Tabel berisi rata-rata dan simpangan baku MAE validation terbaik tiap seed pada skala standar. Angka ini berasal dari run yang berbeda dengan tabel empat model lima epoch di atas dan tidak boleh dicampur sebagai satu ranking dengan anggaran yang sama.

| Konfigurasi | MAE validation rata-rata ± SD |
| --- | ---: |
| LSTM 64 | 0,2687 ± 0,0014 |
| GRU 64 | 0,2693 ± 0,0018 |
| LSTM 32 | 0,2700 ± 0,0009 |
| GRU 32 | 0,2704 ± 0,0013 |
| GRU teregulasi buku | 0,2707 ± 0,0002 |
| Simple RNN 32 | 0,2781 ± 0,0012 |
| Conv1D→GRU 32, GELU | 0,2793 ± 0,0023 |
| Conv1D→GRU 32 | 0,2810 ± 0,0011 |
| Conv1D→GRU 64 | 0,2842 ± 0,0017 |
| Conv1D→GRU buku | 0,2883 ± 0,0051 |
| Conv1D kernel 7, ReLU | 0,2910 ± 0,0092 |
| Conv1D kernel 9, ReLU | 0,2941 ± 0,0109 |
| Conv1D kernel 5, ReLU | 0,2952 ± 0,0068 |
| Conv1D kernel 5, GELU | 0,2955 ± 0,0081 |
| Conv1D kausal terdilasi (`tcn`) | 0,3001 ± 0,0051 |
| Conv1D kernel 3, ReLU | 0,3030 ± 0,0029 |
| Transformer kecil | 0,4134 ± 0,0031 |
| Conv1D buku | 0,4139 ± 0,0053 |
| Persistence | 0,2788 |

Dalam varian Conv1D yang pengaturan lainnya sama, kernel 7 memiliki rata-rata validation terendah dari kernel 3, 5, 7 dan 9. ReLU dan GELU pada kernel 5 hampir sama. Perbedaan ini masih eksploratif karena hanya tiga seed dan tiga epoch. `tcn` adalah tumpukan konvolusi kausal terdilasi sederhana; Transformer kecil ini tidak memakai positional encoding. Hasilnya tidak mewakili semua desain TCN atau Transformer.

Untuk ablation PACF, LSTM 64 dengan delapan channel lag yang dipilih dari train memperoleh **0,2695 ± 0,0007**, dibandingkan **0,2687 ± 0,0014** tanpa channel tersebut. Lag terpilih adalah 1, 2, 4, 5, 6, 7, 8 dan 9 interval sepuluh menit. Tidak terlihat perbaikan rata-rata pada konfigurasi dan anggaran ini; efeknya kecil dan arahnya berbeda antar-seed. Hasil lengkap: [18 konfigurasi](results-exploration/validation_summary.csv), [PACF](results-pacf/validation_summary.csv), dan [kurva validation](results-exploration/validation_curves.png).

## Analisis statistik tambahan: GRU 32, LSTM 64 dan persistence

Setelah eksperimen di atas, lima konfigurasi dilatih ulang selama **tiga epoch** dan diuji pada jendela test yang sama. Hasilnya, rata-rata tiga seed, adalah GRU 32 **2,512 °C**, LSTM 64 **2,526 °C**, dan persistence **2,592 °C**. Angka LSTM tiga epoch ini berbeda dari hasil LSTM lima epoch di atas dan tidak menggunakan bobot yang sama. Seluruh 15 model tiga epoch disimpan di [results-test-shortlist](results-test-shortlist/).

| Model, tiga epoch | MAE test standar rata-rata ± SD | MAE rata-rata (°C) |
| --- | ---: | ---: |
| GRU 32 | 0,2837 ± 0,0043 | 2,51 |
| LSTM 64 | 0,2853 ± 0,0083 | 2,53 |
| GRU 64 | 0,2867 ± 0,0042 | 2,54 |
| Persistence | 0,2927 | 2,59 |
| Conv1D→GRU 32, GELU | 0,2990 ± 0,0010 | 2,65 |
| Conv1D→GRU buku | 0,3140 ± 0,0030 | 2,78 |

![Perbandingan lima model pada data test](results-test-shortlist/top_models_test.png)

Grafik memperlihatkan nilai setiap seed dan rata-ratanya; peringkat test ini bersifat eksploratif karena periode test telah diperiksa untuk beberapa model.

### Aktual dan prediksi menurut waktu

Seperti grafik aktual-versus-prediksi pada eksperimen harga ayam, grafik berikut menunjukkan **rolling-origin forecast**: setiap titik memprediksi suhu 24 jam ke depan memakai observasi yang tersedia pada waktu prediksi. Origin digeser setiap jam dan bobot model tetap; model tidak dilatih ulang pada setiap titik, dan ini bukan ramalan rekursif. Empat minggu dipilih dengan aturan tanggal tetap (mulai 15 Januari dan 15 Juli pada 2015 dan 2016) untuk menunjukkan contoh musim berbeda, bukan keseluruhan periode test.

Garis biru adalah rata-rata **prediksi** dari tiga seed (ensemble), garis hitam adalah suhu aktual, dan garis oranye adalah persistence. Metrik tabel sebelumnya adalah rata-rata **MAE masing-masing seed**, jadi bukan MAE ensemble pada grafik ini. Sumbu waktu mengikuti timestamp asli dataset; empat cuplikan ini bersifat ilustratif dan tidak boleh menggantikan evaluasi test penuh.

Berikut perbandingan enam metode dalam panel yang sama: lima model dan persistence. Setiap panel memakai suhu aktual yang sama.

![Enam metode, minggu mulai 15 Januari 2015](results-rolling/six_methods_2015-01-15.png)

![Enam metode, minggu mulai 15 Juli 2015](results-rolling/six_methods_2015-07-15.png)

![Enam metode, minggu mulai 15 Januari 2016](results-rolling/six_methods_2016-01-15.png)

![Enam metode, minggu mulai 15 Juli 2016](results-rolling/six_methods_2016-07-15.png)

Grafik ini dapat dibuat ulang dengan [plot_six_forecasts.R](plot_six_forecasts.R).

![Rolling forecast GRU 32](results-rolling/rolling_gru32.png)

![Rolling forecast LSTM 64](results-rolling/rolling_lstm64.png)

![Rolling forecast GRU 64](results-rolling/rolling_gru64.png)

![Rolling forecast Conv1D dan GRU dengan GELU](results-rolling/rolling_cnn_gru32_gelu.png)

![Rolling forecast Conv1D dan GRU buku](results-rolling/rolling_cnn_gru_book.png)

Nilai per jam, termasuk masing-masing prediksi seed, tersedia di [rolling_predictions.csv](results-rolling/rolling_predictions.csv). Grafik dapat dibuat ulang dengan [rolling_forecast_plots.R](rolling_forecast_plots.R) menggunakan model tersimpan; script menimpa output dalam `results-rolling`.

Untuk menilai ketidakpastian perbedaan, enam model tersimpan (GRU 32 dan LSTM 64, masing-masing tiga seed) dimuat kembali tanpa training. Prediksi pada **119.590 timestamp** test diselaraskan dan MAE masing-masing diverifikasi terhadap hasil sebelumnya. Perbandingan memakai rata-rata *absolute error* tiga model individual pada setiap timestamp, bukan prediksi rata-rata ensemble.

Interval adalah percentile bootstrap blok bergerak sirkular 95% dengan 2.000 replikasi dan blok utama tujuh hari (1.008 observasi sepuluh menit). Kedua model dan semua seed memakai indeks waktu yang sama pada setiap replikasi. Selisih negatif berarti MAE GRU lebih kecil.

![Interval bootstrap perbedaan MAE](results-statistics/mae_difference_ci.png)

| Perbandingan | Selisih MAE GRU (°C) | Interval 95%, blok 7 hari (°C) |
| --- | ---: | ---: |
| GRU 32 − persistence | **−0,080** | **[−0,119; −0,038]** |
| GRU 32 − LSTM 64 | −0,014 | [−0,034; 0,005] |

Pada interval ini, GRU mengungguli persistence pada periode yang diukur. Interval GRU–LSTM mencakup nol: hasil belum menunjukkan perbedaan yang jelas, dan **bukan bukti bahwa kedua model setara**. Sensitivitas menggunakan blok satu dan 14 hari memberikan kesimpulan arah yang sama: interval GRU–persistence masing-masing [−0,116; −0,043] dan [−0,125; −0,038] °C; interval GRU–LSTM masing-masing [−0,031; 0,003] dan [−0,035; 0,008] °C.

Perbedaan GRU−LSTM untuk seed 2018, 2019 dan 2020 berturut-turut adalah −0,003, −0,056 dan +0,018 °C. Interval bootstrap di atas mengukur variasi temporal **bersyarat pada enam model yang telah dilatih**; ia tidak mencakup ketidakpastian pemilihan model atau variasi training di luar tiga seed. Ketergantungan dan perubahan musiman juga dapat membatasi interpretasi bootstrap blok. Karena model dan periode test sudah dieksplorasi, interval ini bersifat eksploratif dan bukan konfirmasi pada holdout baru. Analisis ini tidak menghitung uji Diebold–Mariano.

Data: [interval semua ukuran blok](results-statistics/block_bootstrap.csv), [perbandingan per seed](results-statistics/seed_comparisons.csv), [prediksi sejajar](results-statistics/aligned_predictions.csv), dan [script analisis](compare_forecasts.R). Script memuat checkpoint tersimpan dan menimpa output pada `results-statistics` jika dijalankan ulang.

## Batasan

- Training dibatasi lima epoch dan 100 batch per epoch agar selesai pada hari yang sama; hasil dapat berubah dengan training lebih lama atau tuning yang terkontrol.
- Tiga seed memakai split kronologis yang sama. Belum ada evaluasi pada beberapa split atau rentang waktu yang independen.
- Periode test sudah pernah dilihat dalam eksperimen eksplorasi sebelumnya. Karena itu hasil test ini bukan estimasi dari holdout yang sepenuhnya belum pernah diperiksa.
- Dalam run lima epoch awal hanya LSTM terpilih diuji pada test; lima konfigurasi diuji kemudian dalam run tiga epoch terpisah. Perbandingan test lainnya tidak tersedia.
- Variasi kernel, aktivasi, TCN, Transformer dan input lag PACF hanya dievaluasi pada validation dalam eksplorasi lanjutan; hasilnya belum diuji pada test.
- Waktu training bukan benchmark yang terkontrol; beban CPU berubah selama run. Dependensi yang dipasang langsung pada container juga dapat hilang jika container dibuat ulang.

## Reproduksi dan data hasil

Run final menggunakan mode full untuk evaluasi, `JENA_EPOCHS=5`, `JENA_TRAIN_STEPS=100`, tiga seed dan model `cnn_book,gru_book,cnn_gru_book,lstm64`. Dari root proyek, dengan dependensi R dan TensorFlow sudah tersedia:

```r
Sys.setenv(JENA_MODE = "full", JENA_EPOCHS = "5", JENA_TRAIN_STEPS = "100",
           JENA_MODELS = "cnn_book,gru_book,cnn_gru_book,lstm64",
           JENA_OUTPUT = "jena-temperature/results-tonight")
source("jena-temperature/jena_temperature.R")
```

**Menjalankan ulang menimpa file dalam direktori output yang dipilih.** Gambar laporan dapat dibuat ulang dari CSV dengan `source("jena-temperature/make_report_figures.R")`. Run menggunakan CPU dalam container, R 4.6.2, `keras3` 1.5.1 dan paket R `tensorflow` 2.20.0.

Data lengkap: [riwayat training](results-tonight/training_history.csv), [validation per seed](results-tonight/validation_results.csv), [ringkasan validation](results-tonight/validation_summary.csv), [test per seed](results-tonight/test_results.csv), [ringkasan test](results-tonight/test_summary.csv), [baseline](results-tonight/baseline.csv), [skala suhu](results-tonight/temperature_scaling.csv), [PACF train](results-tonight/pacf_temperature.csv), dan [informasi sesi](results-tonight/session-info.txt).
