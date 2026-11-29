model_labels <- c(
  model_1 = "Model 1", model_2 = "Model 2", monthly_refit = "RNN fit ulang tiap bulan",
  selected_rnn = "RNN hasil tuning", naive_last_price = "Harga bulan sebelumnya"
)

summarise_predictions <- function(predictions) {
  groups <- split(predictions, list(predictions$protocol, predictions$model_id), drop = TRUE)
  metrics <- do.call(rbind, lapply(groups, function(rows) {
    data.frame(
      protocol = rows$protocol[1L], model_id = rows$model_id[1L], n = nrow(rows),
      mape_pct = mean(rows$ape_pct)
    )
  }))
  metrics <- metrics[order(metrics$protocol, metrics$mape_pct, metrics$model_id), ]
  rownames(metrics) <- NULL
  metrics
}

architecture_data <- function(label, nodes) {
  sizes <- c(4L, nodes, 1L)
  x <- seq(0, 6, length.out = length(sizes))
  labels <- c(list(paste0("L", 1:4)), lapply(nodes, function(n) paste0("h", seq_len(n))), list("ŷ"))
  layers <- c("Empat input lag", paste("Hidden", seq_along(nodes)), "Satu output")
  points <- do.call(rbind, lapply(seq_along(sizes), function(i) {
    data.frame(panel = label, layer = i, x = x[i], y = (sizes[i] + 1) / 2 - seq_len(sizes[i]),
               kind = if (i == 1L) "Input" else if (i == length(sizes)) "Output" else "Hidden",
               node = labels[[i]])
  }))
  connections <- do.call(rbind, lapply(seq_len(length(sizes) - 1L), function(i) {
    current <- points[points$layer == i, ]
    next_layer <- points[points$layer == i + 1L, ]
    endpoints <- expand.grid(from = seq_len(nrow(current)), to = seq_len(nrow(next_layer)))
    data.frame(panel = label, x = x[i] + 0.20, y = current$y[endpoints$from],
               xend = x[i+1L] - 0.20, yend = next_layer$y[endpoints$to])
  }))
  hidden <- seq_along(nodes) + 1L
  state <- data.frame(panel = label, x = x[hidden], y = 2.38, yend = (nodes - 1) / 2 + 0.39)
  boxes <- data.frame(panel = label, xmin = x[hidden] - 0.26, xmax = x[hidden] + 0.26,
                      ymin = -(nodes - 1) / 2 - 0.39, ymax = (nodes - 1) / 2 + 0.39)
  layer_labels <- data.frame(panel = label, x = x, text = layers, y = -2.18)
  list(points = points, connections = connections, state = state, boxes = boxes,
       layer_labels = layer_labels)
}

plot_architecture <- function(selected) {
  structures <- list(
    architecture_data("Model 1  ·  logistic", 3L),
    architecture_data("Model 2  ·  logistic", c(3L, 2L)),
    architecture_data(paste0("RNN hasil tuning  ·  ", selected$config_id, " / ", selected$activation),
                      hidden_nodes(selected$architecture))
  )
  panels <- vapply(structures, function(s) s$points$panel[1L], character(1))
  combine <- function(key) {
    rows <- do.call(rbind, lapply(structures, function(s) s[[key]]))
    rows$panel <- factor(rows$panel, levels = panels)
    rows
  }
  g <- ggplot2::ggplot() +
    ggplot2::geom_rect(data = combine("boxes"),
                       ggplot2::aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax),
                       fill = "#F2F5FB", colour = "#A4B1CC", linewidth = 0.45) +
    ggplot2::geom_segment(
      data = combine("connections"), ggplot2::aes(x = x, y = y, xend = xend, yend = yend),
      colour = "#8294A7", linewidth = 0.4,
      arrow = grid::arrow(length = grid::unit(0.11, "cm"), type = "closed")
    ) +
    ggplot2::geom_segment(
      data = combine("state"), ggplot2::aes(x = x, y = y, xend = x, yend = yend),
      colour = "#7C3587", linewidth = 0.55, linetype = "dashed",
      arrow = grid::arrow(length = grid::unit(0.14, "cm"), type = "closed")
    ) +
    ggplot2::geom_text(data = combine("state"), ggplot2::aes(x = x), y = 2.7,
                       label = "State t−1", colour = "#6C2B72", size = 3.3) +
    ggplot2::geom_point(data = combine("points"), ggplot2::aes(x = x, y = y, fill = kind),
                        shape = 21, size = 8, colour = "white", stroke = 0.6) +
    ggplot2::geom_text(data = combine("points"), ggplot2::aes(x = x, y = y, label = node),
                       colour = "white", size = 3.6, fontface = "bold") +
    ggplot2::geom_text(data = combine("layer_labels"), ggplot2::aes(x = x, y = y, label = text),
                       size = 3.4, colour = "#253650") +
    ggplot2::scale_fill_manual(values = c(Input = "#257179", Hidden = "#3653A1", Output = "#AD5624"),
                              guide = "none") +
    ggplot2::facet_wrap(~panel, ncol = 1) +
    ggplot2::coord_cartesian(xlim = c(-0.95, 6.95), ylim = c(-2.55, 3.05)) +
    ggplot2::labs(
      title = "Arsitektur jaringan recurrent",
      subtitle = "L1–L4 adalah empat lag harga. Panah putus-putus membawa state bulan sebelumnya."
    ) +
    ggplot2::theme_void(base_size = 12) +
    ggplot2::theme(
      plot.margin = ggplot2::margin(12, 14, 8, 14),
      plot.title = ggplot2::element_text(face = "bold", margin = ggplot2::margin(b = 6)),
      plot.subtitle = ggplot2::element_text(colour = "#47556A", margin = ggplot2::margin(b = 10)),
      strip.text = ggplot2::element_text(face = "bold", colour = "#253650",
                                        margin = ggplot2::margin(6, 0, 4, 0)),
      panel.border = ggplot2::element_rect(fill = NA, colour = "#D8DFEA", linewidth = 0.4),
      panel.spacing = grid::unit(0.10, "in")
    )
  g
}

make_figures <- function(chicken, book, test, metrics, ranking, selected, directory) {
  base_theme <- ggplot2::theme_minimal(base_size = 12) +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", colour = "#162C47"),
      plot.subtitle = ggplot2::element_text(colour = "#47556A"),
      panel.grid.minor = ggplot2::element_blank(),
      plot.margin = ggplot2::margin(10, 14, 10, 12)
    )
  save <- function(plot, file, width = 9, height = 5) {
    ggplot2::ggsave(file.path(directory, file), plot = plot, width = width, height = height,
                    dpi = 160, bg = "white")
  }
  last_train <- chicken$lagged$date[max(development_rows)]
  history <- ggplot2::ggplot(chicken$raw, ggplot2::aes(date, price)) +
    ggplot2::geom_line(colour = "#155277", linewidth = 0.85) +
    ggplot2::geom_vline(xintercept = last_train, colour = "#9B4A34", linetype = "dashed") +
    ggplot2::labs(title = "Harga bulanan ayam di Georgia docks",
                  subtitle = "Agustus 2001–Juli 2016 · garis putus-putus menandai akhir data pengembangan",
                  x = "Bulan", y = "Harga (sen AS per pon)") + base_theme
  save(history, "chicken_price_history.png")

  loss <- transform(book$loss, model = unname(model_labels[model_id]))
  loss_plot <- ggplot2::ggplot(loss, ggplot2::aes(epoch, loss, colour = model)) +
    ggplot2::geom_line(linewidth = 0.7) +
    ggplot2::scale_colour_manual(values = c("Model 1" = "#155277", "Model 2" = "#AB4E55")) +
    ggplot2::labs(title = "Loss training per epoch",
                  subtitle = "Reproduksi pengaturan Model 1 dan Model 2 dari buku",
                  x = "Epoch", y = "Loss L1 (skala model)", colour = NULL) + base_theme
  save(loss_plot, "book_training_loss.png")

  fitted_plot <- ggplot2::ggplot(book$fitted, ggplot2::aes(actual, predicted)) +
    ggplot2::geom_abline(slope = 1, intercept = 0, colour = "#65748C", linetype = "dashed") +
    ggplot2::geom_point(colour = "#155277", alpha = 0.65, size = 2) +
    ggplot2::coord_equal() +
    ggplot2::labs(title = "Aktual vs fitted Model 1 pada data latih",
                  subtitle = "Reproduksi scatterplot buku · nilai log harga yang sudah diskalakan",
                  x = "Aktual", y = "Fitted") + base_theme
  save(fitted_plot, "book_training_fitted.png", width = 7.3)

  actual <- unique(test[c("date", "actual_price")])
  curves <- rbind(
    data.frame(date = actual$date, value = actual$actual_price, model_id = "actual"),
    data.frame(date = test$date, value = test$predicted_price, model_id = test$model_id)
  )
  style <- c(actual = "#23262B", model_1 = "#19799A", model_2 = "#8A4476",
             selected_rnn = "#C24B28", monthly_refit = "#287046", naive_last_price = "#6E6221")
  model_order <- names(style)
  curves$model_id <- factor(curves$model_id, levels = model_order)
  test_mape <- metrics[metrics$protocol == "walk_forward", ]
  legend <- c(actual = "Harga aktual",
              setNames(sprintf("%s (%.2f%%)", model_labels[test_mape$model_id], test_mape$mape_pct),
                       test_mape$model_id))
  forecast_plot <- ggplot2::ggplot(curves, ggplot2::aes(date, value, colour = model_id, linetype = model_id)) +
    ggplot2::geom_line(linewidth = 0.86) +
    ggplot2::geom_point(size = 2.1) +
    ggplot2::scale_colour_manual(values = style, labels = legend[model_order], breaks = model_order) +
    ggplot2::scale_linetype_manual(values = c("solid", "dashed", "dotdash", "solid", "longdash", "dotted"),
                                 breaks = model_order, labels = legend[model_order]) +
    ggplot2::scale_x_date(date_breaks = "1 month", date_labels = "%m/%Y") +
    ggplot2::labs(title = "Harga aktual dan prediksi satu bulan ke depan",
                  subtitle = "Data uji Februari–Juli 2016 · angka dalam legenda adalah MAPE",
                  x = "Bulan target", y = "Harga (sen AS per pon)", colour = NULL, linetype = NULL) +
    base_theme +
    ggplot2::theme(legend.position = "bottom") +
    ggplot2::guides(colour = ggplot2::guide_legend(nrow = 2, byrow = TRUE))
  save(forecast_plot, "test_actual_vs_forecast.png", width = 10.4, height = 5.65)

  summaries <- ranking[ranking$eligible, ]
  summaries$setting <- sprintf("%s | %.2f | %d", summaries$architecture, summaries$learning_rate,
                               summaries$epochs)
  summaries$activation <- factor(summaries$activation, levels = activations)
  tuning_plot <- ggplot2::ggplot(summaries, ggplot2::aes(mean_mape_pct, setting, colour = activation)) +
    ggplot2::geom_errorbar(
      ggplot2::aes(xmin = mean_mape_pct - sd_mape_pct, xmax = mean_mape_pct + sd_mape_pct),
      orientation = "y", width = 0.22, linewidth = 0.58
    ) +
    ggplot2::geom_point(size = 2.9) +
    ggplot2::geom_point(data = summaries[summaries$config_id == selected$config_id, ],
                         shape = 21, colour = "#23262B", fill = NA, size = 5, stroke = 0.9) +
    ggplot2::facet_wrap(~activation, nrow = 1, drop = FALSE) +
    ggplot2::scale_colour_manual(values = c(logistic = "#155277", tanh = "#287046", Gompertz = "#AB4E55"),
                                guide = "none") +
    ggplot2::labs(title = "Perbandingan MAPE validasi RNN",
                  subtitle = "Rata-rata ± simpangan baku dari 3 fold × 3 seed · lingkaran menandai konfigurasi terpilih",
                  x = "MAPE validasi (%)", y = "Hidden layer | learning rate | epoch") + base_theme +
    ggplot2::theme(strip.text = ggplot2::element_text(face = "bold"))
  missing <- setdiff(activations, as.character(summaries$activation))
  if (length(missing)) {
    note <- data.frame(activation = factor(missing, levels = activations),
                       x = mean(range(summaries$mean_mape_pct)),
                       y = sort(unique(summaries$setting))[ceiling(length(unique(summaries$setting)) / 2)])
    tuning_plot <- tuning_plot + ggplot2::geom_label(
      data = note, ggplot2::aes(x = x, y = y), inherit.aes = FALSE,
      label = "Fit lengkap tidak tersedia", fill = "white", colour = "#47556A", size = 3.1
    )
  }
  save(tuning_plot, "validation_mape.png", width = 11, height = 5.7)
  save(plot_architecture(selected), "rnn_architecture.png", width = 9.4, height = 8.6)
}

markdown_table <- function(data) {
  heading <- paste0("| ", paste(names(data), collapse = " | "), " |")
  separator <- paste0("| ", paste(rep("---", ncol(data)), collapse = " | "), " |")
  rows <- apply(data, 1, function(fields) paste0("| ", paste(fields, collapse = " | "), " |"))
  c(heading, separator, rows)
}

pct_text <- function(x, digits = 3L) {
  paste0(formatC(x, format = "f", digits = digits, decimal.mark = ","), "%")
}

write_report <- function(book, trials, ranking, selected, metrics, test, path) {
  test_metrics <- metrics[metrics$protocol == "walk_forward", ]
  selected_test <- test_metrics$mape_pct[test_metrics$model_id == "selected_rnn"]
  naive_test <- test_metrics$mape_pct[test_metrics$model_id == "naive_last_price"]
  delta <- selected_test - naive_test
  comparison <- if (abs(delta) < 0.0005) {
    "MAPE RNN hasil tuning dan pembanding harga bulan sebelumnya sama hingga tiga desimal."
  } else {
    sprintf("MAPE RNN hasil tuning %s poin persentase %s dari pembanding harga bulan sebelumnya.",
            formatC(abs(delta), digits = 3L, format = "f", decimal.mark = ","),
            if (delta < 0) "lebih kecil" else "lebih besar")
  }

  matched <- ranking[
    ranking$architecture == selected$architecture &
      ranking$learning_rate == selected$learning_rate & ranking$epochs == selected$epochs, ]
  matched <- matched[match(activations, matched$activation), ]
  matched_mape <- ifelse(matched$eligible, pct_text(matched$mean_mape_pct), "Fit tidak lengkap")
  fields <- c("architecture", "learning_rate", "epochs", "activation")
  alternatives <- lapply(fields[1:3], function(changed) {
    other_fields <- setdiff(fields, changed)
    same <- Reduce(`&`, lapply(other_fields, function(field) ranking[[field]] == selected[[field]]))
    ranking[same & ranking[[changed]] != selected[[changed]], ]
  })
  neighbors <- do.call(rbind, c(list(selected), alternatives))
  hyperparameter_table <- markdown_table(data.frame(
    Perbandingan = c("Terpilih", "Ganti hidden layer", "Ganti learning rate", "Ganti jumlah epoch"),
    ID = neighbors$config_id, 'Hidden layer' = neighbors$architecture,
    'Learning rate' = formatC(neighbors$learning_rate, digits = 2L, format = "f", decimal.mark = ","),
    Epoch = neighbors$epochs,
    'MAPE validasi' = ifelse(neighbors$eligible, pct_text(neighbors$mean_mape_pct), "Fit tidak lengkap"),
    check.names = FALSE
  ))
  book_metrics <- metrics[metrics$protocol == "book", ]
  book_metrics <- book_metrics[match(book_configs$config_id, book_metrics$model_id), ]
  reference <- tapply(book$comparison$book_ape_pct, book$comparison$model_id, mean)
  max_error <- tapply(abs(book$comparison$prediction_difference), book$comparison$model_id, max)
  book_mape <- markdown_table(data.frame(
    Model = unname(model_labels[book_metrics$model_id]),
    'MAPE dari tabel buku' = pct_text(reference[book_metrics$model_id]),
    'MAPE hasil reproduksi' = pct_text(book_metrics$mape_pct),
    'Selisih prediksi maksimum (sen AS per pon)' =
      formatC(max_error[book_metrics$model_id], digits = 3L, format = "f", decimal.mark = ","),
    check.names = FALSE
  ))
  correlations <- markdown_table(data.frame(
    Model = unname(model_labels[book$diagnostics$model_id]),
    Buku = formatC(book$diagnostics$book_training_correlation, digits = 5L, format = "f", decimal.mark = ","),
    Reproduksi = formatC(book$diagnostics$training_correlation, digits = 5L, format = "f", decimal.mark = ","),
    check.names = FALSE
  ))
  test_mape <- markdown_table(data.frame(
    Model = unname(model_labels[test_metrics$model_id]), 'MAPE uji' = pct_text(test_metrics$mape_pct),
    Bulan = test_metrics$n, check.names = FALSE
  ))
  selected_months <- test[test$model_id == "selected_rnn", ]
  monthly <- markdown_table(data.frame(
    Bulan = format(selected_months$date, "%Y-%m"),
    Aktual = formatC(selected_months$actual_price, digits = 2L, format = "f", decimal.mark = ","),
    Prediksi = formatC(selected_months$predicted_price, digits = 2L, format = "f", decimal.mark = ","),
    APE = pct_text(selected_months$ape_pct),
    check.names = FALSE
  ))
  actual_match <- max(abs(book$comparison$actual_difference)) < 0.005
  valid_fits <- sum(trials$status == "ok")
  valid_count <- vapply(activations, function(activation) {
    sum(trials$activation == activation & trials$status == "ok")
  }, integer(1))
  eligible_count <- vapply(activations, function(activation) {
    sum(ranking$activation == activation & ranking$eligible)
  }, integer(1))
  fits_by_activation <- markdown_table(data.frame(
    Aktivasi = activations, 'Fit valid' = paste0(valid_count, "/72"),
    'Konfigurasi dengan 9 fit valid' = paste0(eligible_count, "/8"), check.names = FALSE
  ))
  errors <- unique(trials$detail[trials$status == "failed"])
  failure_notes <- if (length(errors)) {
    c("", paste0("Pesan error dari fit yang gagal adalah ", paste(sprintf("`%s`", errors), collapse = " dan "),
                 ". Rincian per konfigurasi, fold, dan seed ada di [hasil fit validasi](results/validation_trials.csv)."),
      "Hanya konfigurasi dengan sembilan fit berhingga yang ikut pemeringkatan MAPE.")
  }
  report <- c(
    "# Prediksi harga ayam bulanan dengan RNN",
    "",
    sprintf("Aku menjalankan ulang contoh RNN dari Bab 3 Lewis (2017), lalu membandingkan 24 konfigurasi. %s terpilih dari validasi dengan MAPE %s. Pada enam bulan uji, MAPE model ini %s. MAPE terkecil pada periode itu adalah %s, dari **%s**.",
            selected$config_id, pct_text(selected$mean_mape_pct), pct_text(selected_test),
            pct_text(test_metrics$mape_pct[1L]), unname(model_labels[test_metrics$model_id[1L]])),
    "",
    "## Data dan cara menjalankan",
    "",
    "Aku memakai data `astsa::chicken`, yaitu harga bulanan ayam utuh di Georgia docks dalam **sen AS per pon**. Seri resmi berisi 180 observasi dari Agustus 2001 sampai Juli 2016. Narasi buku menyebut Desember 2015 dan tabelnya memuat Februari–Juli 2016. Aku memakai indeks seri untuk menetapkan tanggal. [Dokumentasi data](https://cran.r-project.org/web/packages/astsa/refman/astsa.html#chicken)",
    "",
    "Acuan kode adalah N. D. Lewis (2017), *Neural Networks for Time Series Forecasting with R*, Bab 3, bagian “Example - Forecasting the Whole Bird Spot Price of Chicken”, hlm. 75–91.",
    "",
    "Empat lag harga menjadi input model. Misalnya, prediksi Februari menggunakan harga Januari sampai Oktober. Setelah empat bulan pertama terbuang karena lag belum lengkap, ada 176 baris. Baris 1–170 dipakai untuk pengembangan, dan baris 171–176 untuk evaluasi Februari–Juli 2016.",
    "",
    "![Seri harga historis dan akhir data pengembangan](results/chicken_price_history.png)",
    "",
    "Jalankan dari root `rstudio/` dengan PowerShell. Setelah mengambil repo di komputer lain, pulihkan library proyek dengan `Rscript -e 'renv::restore()'`.",
    "",
    "```powershell",
    "Rscript .\\rnn-chicken-price\\run.R --smoke",
    "Rscript .\\rnn-chicken-price\\run.R --full",
    "```",
    "",
    "## Reproduksi contoh buku",
    "",
    "Model 1 punya tiga node dalam satu hidden layer. Model 2 memakai dua hidden layer dengan tiga dan dua node. Untuk contoh one-step, aku melatih ulang jaringan dua node pada setiap bulan. Ketiganya mengikuti konfigurasi buku dengan learning rate 0,05, 500 epoch, aktivasi `logistic`, dan seed 2018.",
    "",
    "Aku mengikuti cara buku menghitung min-max scaling dari seluruh seri untuk reproduksi ini. Karena skala itu ikut melihat periode uji, angka di bagian ini berfungsi untuk mengecek alur dan selisih terhadap buku. Untuk Model 1 dan Model 2, input prediksi dimulai dari blok uji. Untuk model yang di-fit ulang, fungsi prediksi menerima satu baris lag setiap kali. Versi paket yang dipakai adalah `rnn` 1.9.1, sementara buku mencatat versi 0.8.0. [Paket rnn](https://cran.r-project.org/web/packages/rnn/index.html)",
    "",
    if (actual_match) "Keenam harga aktual cocok dengan tabel buku hingga dua angka desimal." else
      "Ada selisih harga aktual dengan tabel buku. Nilai per bulan tersedia di tabel pembanding.",
    "",
    correlations, "", book_mape, "",
    "MAPE referensi dihitung dari prediksi yang sudah dibulatkan di tabel buku. MAPE hasil reproduksi memakai presisi penuh. [Perbandingan nilai per bulan](results/book_comparison.csv)",
    "",
    "![Loss training per epoch](results/book_training_loss.png)",
    "",
    "![Aktual dan fitted Model 1 pada data latih](results/book_training_fitted.png)",
    "",
    "## Eksperimen hyperparameter dan activation function",
    "",
    "Aku mencoba dua arsitektur (3 node dan 3+2 node), learning rate 0,01 dan 0,05, serta 250 dan 500 epoch. Fungsi aktivasi yang diuji adalah `logistic`, `tanh`, dan `Gompertz`. Paket menerapkan pilihan itu pada hidden layer dan output. [Dokumentasi trainr](https://cran.r-project.org/web/packages/rnn/refman/rnn.html#trainr)",
    "",
    "Untuk setiap konfigurasi, aku pakai tiga fold berurutan dan seed 2018, 2019, serta 2020. Periode validasi per fold masing-masing Agustus 2014–Januari 2015, Februari–Juli 2015, dan Agustus 2015–Januari 2016. Skala harga dihitung dari data latih di tiap fold. Aku memilih konfigurasi berdasarkan rata-rata MAPE validasi dan menyimpan pilihan itu sebelum menghitung MAPE uji.",
    "",
    sprintf("Ada **%d dari %d fit validasi** dengan hasil berhingga. Konfigurasi terpilih **%s** memakai hidden layer **%s**, learning rate **%s**, **%d epoch**, dan **%s**. Simpangan baku MAPE dari sembilan fit adalah **%s**.",
            valid_fits, nrow(trials), selected$config_id, selected$architecture,
            formatC(selected$learning_rate, digits = 2L, format = "f", decimal.mark = ","),
            selected$epochs, selected$activation, pct_text(selected$sd_mape_pct)),
    "",
    fits_by_activation, failure_notes,
    "",
    "Pada `rnn` 1.9.1, pilihan aktivasi dipakai saat forward pass. Backpropagation untuk vanilla RNN memakai fungsi turunan logistik `x * (1 - x)` pada hidden layer dan output. Karena itu, hasil perbandingan berlaku untuk cara paket ini menjalankan pilihan aktivasi tersebut. [Kode backpropagation](https://raw.githubusercontent.com/bquast/rnn/master/R/backprop_r.R) · [Kode fungsi turunan](https://raw.githubusercontent.com/bquast/sigmoid/master/R/sigmoid.R)",
    "",
    "Untuk melihat pengaruh aktivasi, tabel ini memakai arsitektur, learning rate, dan jumlah epoch yang sama dengan konfigurasi terpilih.",
    "",
    markdown_table(data.frame(Aktivasi = activations, 'MAPE validasi rata-rata' = matched_mape,
                              check.names = FALSE)), "",
    "Untuk hyperparameter, aku bandingkan konfigurasi terpilih dengan tiga konfigurasi yang masing-masing berbeda pada satu pengaturan saja.",
    "",
    hyperparameter_table, "",
    "![Perbandingan MAPE validasi menurut konfigurasi dan aktivasi](results/validation_mape.png)",
    "",
    "![Arsitektur Model 1, Model 2, dan RNN hasil tuning](results/rnn_architecture.png)",
    "",
    "## Hasil uji Februari–Juli 2016",
    "",
    "Setiap prediksi menggunakan informasi yang tersedia sebelum bulan target. Contohnya, harga Februari masuk sebagai lag untuk Maret setelah harga Februari diketahui. Aku memasukkan urutan lag dari awal seri sampai bulan target agar jaringan membentuk state dari riwayat yang tersedia. Model dengan bobot tetap memakai scaler dari 170 baris pengembangan. RNN dua node menghitung kembali bobot dan scaler setelah tiap bulan tersedia. Pembanding sederhana memakai harga aktual bulan sebelumnya sebagai prediksi.",
    "",
    "Setelah prediksi dikembalikan ke skala harga asli, aku menghitung APE sebagai selisih absolut terhadap aktual dibagi aktual, dikali 100. MAPE adalah rata-rata APE dari enam bulan uji. Contohnya, harga aktual 100 dengan prediksi 90 punya APE 10%.",
    "",
    test_mape, "",
    comparison,
    "Enam bulan ini memberi gambaran hasil pada periode yang diuji. Hasilnya juga bergantung pada tersedianya harga aktual bulan sebelumnya dan rentang harga pada data latih.",
    "",
    "![Harga aktual melawan prediksi satu bulan ke depan](results/test_actual_vs_forecast.png)",
    "",
    "**Prediksi bulanan RNN hasil tuning**",
    "",
    monthly, "",
    "Tabel lengkap bisa dicek dari [prediksi dan APE tiap metode](results/test_predictions.csv), [ringkasan MAPE](results/test_mape.csv), [hasil 216 fit](results/validation_trials.csv), [pemeringkatan](results/validation_ranking.csv), dan [konfigurasi terpilih](results/selected_config.csv). [Informasi sesi R](results/session-info.txt)"
  )
  writeLines(enc2utf8(report), path, useBytes = TRUE)
}
