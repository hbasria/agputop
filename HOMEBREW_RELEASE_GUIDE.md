# Homebrew Dağıtım Rehberi

Bu rehber, `agputop` projesinin Homebrew üzerinden (`brew install agputop`) kullanıcılara sunulabilmesi için yapmanız gerekenleri adım adım açıklar.

## 1. Yeni Sürüm (Release) Yayınlama
Kullanıcılarınızın yeni özellikleri alabilmesi için GitHub'da bir sürüm (release) oluşturmalısınız. 

1. Kodunuzu `main` branch'ine push'layın.
2. GitHub'da deponuzun anasayfasında **"Releases"** kısmına tıklayın ve **"Draft a new release"** seçeneğini seçin.
3. Yeni bir etiket (tag) belirleyin, örneğin `v1.0.0`
4. Başlık ve açıklama girin.
5. (Opsiyonel ama önerilir) Intel ve Apple Silicon Mac'ler için uygulamanızı derleyerek oluşan `agputop-x86_64` ve `agputop-arm64` binary dosyalarını bu sürüme ek (asset) olarak yükleyin. Bu adım `install.sh` kullananlar için önemlidir. 
6. **"Publish release"** butonuna basın.

## 2. Kendi Homebrew Tap'inizi Oluşturma
Kullanıcıların `brew tap hbasria/agputop` diyerek uygulamanızı bulabilmesi için özel bir depo (tap) oluşturmanız gerekir.

1. GitHub'da `homebrew-agputop` adında **public** yeni bir repository (depo) oluşturun.
2. Bilgisayarınızda bu repoyu klonlayın:
   ```bash
   git clone https://github.com/hbasria/homebrew-agputop.git
   cd homebrew-agputop
   ```

## 3. Formula Dosyasını Tap'e Ekleme ve Güncelleme
Oluşturduğumuz `agputop.rb` dosyasını bu yeni Tap deposuna koyacağız ve her yeni sürümde güncelleyeceğiz.

1. Ana projenizdeki `Formula/agputop.rb` dosyasını `homebrew-agputop` dizininize kopyalayın.
2. `agputop.rb` dosyasının içini açın:
   - `url` kısmını az önce oluşturduğunuz sürümün `.tar.gz` bağlantısıyla değiştirin.
     *(Örnek: `https://github.com/hbasria/agputop/archive/refs/tags/v1.0.0.tar.gz`)*
   - `sha256` değerini güncellemeniz gerekir. Gerçek SHA256 değerini bulmak için terminalde şu komutu çalıştırın:
     ```bash
     curl -sL https://github.com/hbasria/agputop/archive/refs/tags/v1.0.0.tar.gz | shasum -a 256
     ```
     Çıkan karmaşık değeri (hash) `agputop.rb` dosyasındaki `sha256` satırına yapıştırın.
3. Değişiklikleri `homebrew-agputop` deponuza gönderin (commit & push):
   ```bash
   git add agputop.rb
   git commit -m "Update agputop to v1.0.0"
   git push origin main
   ```

## 4. Kullanıcıların Kurulumu
Artık herhangi bir Mac kullanıcısı şu komutlarla uygulamanızı kurabilir:

```bash
brew tap hbasria/agputop
brew install agputop
```

> **Not:** Kullanıcıların `sudo` yazmadan `agputop` kullanabilmesi için Homebrew kurulumunun sonunda ekranda beliren talimatları (`caveats`) uygulamaları gerekir.

## Sürüm Güncelleme Döngüsü
Gelecekte kodda bir değişiklik yaptığınızda ve örneğin `v1.0.1` sürümünü çıkarttığınızda sırasıyla yapmanız gerekenler:
1. `agputop` deposunda GitHub'da yeni sürüm (v1.0.1) oluşturun.
2. `homebrew-agputop` deposuna gidin.
3. `agputop.rb` içindeki `url` ve `sha256` değerlerini yeni v1.0.1 sürümüne göre güncelleyin.
4. Bu güncellemeyi deponuza push'layın.
5. Kullanıcılar `brew upgrade agputop` komutu ile yeni sürüme geçebilecekler.
