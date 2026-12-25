# RAMCleaner

Windows 10 ve 11 için sıfır bağımlılıkla çalışan açık kaynaklı bellek bakım aracı. Windows ile gelen PowerShell 5.1 ve yerel API'leri kullanır.

## Kullanım

**v1.7.2**: Çift tıklama klasik RAM CLEANER ekranı, otomatik sürüm denetimi ve kısa bellek analizini açar. Yalnızca doğrulanmış yüksek fiziksel bellek baskısı ve anlamlı bekleme belleği birlikte varsa tek bir açık kullanıcı onayı ve Windows izniyle Standby List bakımı denenebilir; normal veya eksik ölçümlerde ve yalnız commit baskısında atlanır. DNS, pano, geçici dosyalar, çalışma kümeleri ve Modified List kendiliğinden değiştirilmez. Başarı, Windows'un işlemi kabul ettiğini ifade eder; daha yüksek FPS veya sistem hızını garanti etmez. Windows normalde bekleme belleğini gerektiğinde yeniden kullanır; temizlemek önbellek isabetlerini azaltabilir. Sorununuz yoksa düzenli bellek temizliği gerekli değildir.

- Kararlı paketleri [GitHub Releases](https://github.com/brsbrkctn/RAMCleaner/releases) sayfasından indirin ve ZIP dosyasını çıkarın. v1.7.2 paketi GitHub Releases üzerinden sunulur. Eski sürümden geçerken yeni ZIP dosyasını ayrı bir klasöre çıkarın.
- `RAM_Temizle.bat`: otomatik denetim ve analiz başlatır; gereksiz bakım yapmaz. Menü seçimi gerekmez.
- `CreateDesktopShortcut.bat`: normal yetkiyle doğrulanmış kalıcı masaüstü kısayolu oluşturur. Eski sürümden geçişte bir kez çalıştırın; önceki kısayol yedeği korunur.
- `RAM_Temizle.bat --analyze`: yalnızca analiz; çıkış seçimi beklemez.
- `RAM_Temizle.bat --clean`: açıkça Standby bakımını seçer; yönetici izni isteyebilir.
- `RAM_Temizle.bat --silent`: Standby List işlemi ve kısa masaüstü bildirimi.
- `RAM_Temizle.bat --dry-run`: otomatik analiz ve koşullu bakım planı; `--clean --dry-run` veya `--silent --dry-run` bakım planını UAC, ağ isteği ya da temizlik olmadan gösterir.
- `OtoTemizle_Kur.bat`: mevcut görev varsa yeniler, yalnızca görevi oluşturan yönetici kullanıcının oturumu açıldığında Standby işlemi yapar. Kaldırmak için `OtoTemizle_Kaldir.bat`. Eski kurulumları güncel dosyalarla yeniden kurun. Görevin Son Çalıştırma Sonucu alanı 0 (başarı), 1 (işlem hatası), 2 (geçersiz seçenek) kodlarını gösterir. Görev oluşturma gerçek bellek temizliğinin başarılı olduğunu garanti etmez; dosyalar taşınırsa görevi yeniden kurun. Güvendiğiniz ayrı bir klasörden çalıştırın; yönetici yetkili görev o klasördeki betiği çalıştırır.

### Klasik açılış ekranı

Donanım, özel bellek kullanımına göre en büyük üç işlem grubu, RAM kullanım çubuğu, commit ve bellek durumu varsayılan ekranda görünür. Geçici dosya (yalnız 7 günden eski, doğrudan kullanıcı Temp dosyaları), Windows Update indirme önbelleği, GPU/DirectX önbelleği, kullanıcı hata raporları ve Geri Dönüşüm Kutusu hakkında salt okunur ölçüm yapılır. Dosya taraması süre ve kayıt sayısı ile sınırlıdır; kısmi ölçümler açıkça belirtilir. Hiçbir dosya silinmez, içeriği okunmaz veya silinebilir olduğu varsayılmaz. Pano ve DNS değişmez.

Yeni veya doğrudan 1.7.2 başlatıcı sekiz saniyelik görünür geri sayım gösterir. Önceki kalıcı 1.7.1 başlatıcısı 1.7.2 içeriğini çalıştırdığında raporun okunması için beş saniye ayrılır, sonra önceki başlatıcı kendi kapanma beklemesini uygular. Güvenlik için başlatıcının kendisi otomatik üzerine yazılmaz. Geliştirici uyumluluk sözleşmesi: 1.7.1 başlatıcı yeni içeriği -Auto -ActivePayload ile çağırır; 1.7.2 ve üzeri başlatıcılar ayrıca -ParentOwnsCountdown gönderir. İndirilen içerik yükseltme veya bakım onayı istemeden normal yetkiyle rapor üretir. Yalnız kalıcı başlatıcı kapanış ve gerekirse açık bakım onayından sorumludur; gelecekteki sürümler bu parametreleri ve sekiz dosyalık ZIP biçimini korumalıdır.

### Bellek analizi

Analiz, Windows'un kullanılabilir fiziksel belleğini (geri kazanılabilir önbellek dahil) ve ayrılan bellek (commit) kullanımını/sınırını ayrı gösterir. Commit RAM kullanımı değildir. Düşük kullanılabilir bellek ve yüksek commit için ihtiyatlı anlık uyarı eşikleri kullanılır: kullanılabilir RAM 512 MB veya toplamın %5'inden büyük olan eşikten düşükse ya da commit %90'a ulaşırsa yüksek; 1 GB veya %10 eşiğinden düşükse ya da commit %80'e ulaşırsa takip önerilir. Eksik ölçümde kesin sonuç verilmez. Tek ölçüm, sürekli sayfalama veya performans kaybı teşhisi değildir. Önbelleği boşaltmak performansı düşürebilir; commit sorununu çözmez.

### Güvenli güncelleme

Normal yetkili açılışta resmî GitHub Releases kararlı sürüm metadata'sı ve beklenen ZIP'in SHA-256 değeri doğrulanır. Sürüm, sekiz dosyalık liste, boyut ve güvenli yollar denetlenir. Paket, LocalAppData altında RAMCleaner/versions/vX.Y.Z klasörüne hazırlanır, dosya hashleri tekrar doğrulanır ve etkin sürüm kaydı atomik değiştirilir. Başarısız kurulum mevcut sürümü değiştirmez. İndirilen kod aynı açılışta çalıştırılmaz; sonraki normal açılışta doğrulanmış etkin sürüm kullanılır. Önceki sürüm ve etkin kayıt korunur. Bozuk etkin kayıt veya dosya tespit edilirse önceki doğrulanmış kayıt ya da mevcut başlatıcı kullanılır. Hiçbir indirme yönetici yetkisiyle yapılmaz.

Eski 1.5.0/1.5.1 başlatıcısı yeni ZIP dosyasını mevcut klasöre açabilir (eski doğrulamasız güncelleyici geçmişten kaldığı için güvenli güncelleme garantisi vermez). Yeni betik eski başlatıcıdan tek başına SkipUpdate ile çağrıldığında sadece analiz gösterir, temizleme veya yeniden başlatma yapmaz; sonraki kullanımda güncellenmiş BAT dosyasını normal yetkiyle açın. Eski yönetici olarak açılan kısayol yerine bir kez kalıcı kısayol oluşturun. Eski 1.6 sürümü yalnızca güncelleme bildirir; 1.7.0 sürümü de yeni paketi ayrı klasöre kurar fakat kendi kısayolunu yönlendirmez. İlk kez 1.7.1 paketini doğrulayıp açtıktan sonra CreateDesktopShortcut.bat aracını bir kez çalıştırın. Bu araç resmî paketten doğrulanmış kalıcı başlatıcıyı RAMCleaner/launcher altında kurar. Bundan sonra aynı kısayol sonraki kararlı sürümlerde kullanılır; eski sürüm klasörleri ve önceki kısayol yedeği korunur. İnternet yoksa mevcut sürüm çalışır. Ana daldan ham dosya indirme veya kurulu dosyaların üstüne yazma yapılmaz.

Ayrıntılı analiz ayrıca RAM modüllerinin kapasite, tür ve yapılandırılan hız bilgisini, en yüksek özel bellekli üç işlem grubunu salt okunur gösterir; özel bellek fiziksel RAM değildir. Sistem ayarı veya süreç sonlandırma yapılmaz.

### Gelişmiş seçenekler

Komutları betiğin klasöründeki Windows PowerShell 5.1 üzerinden çalıştırın. PowerShell betiğinin doğrudan, parametresiz çalıştırılması önceki Standby bakım davranışını korur; analiz için -Analyze seçin. Bellek işlemleri yönetici izni gerektirir. `-SkipUpdate` çevrimiçi sürüm bildirimini kapatır. Güncelleme denetimi yeni sürümü bildirir. Otomatik açılış veya `--check-update` ile kontrol, `--install-update` ile açıkça onaylanan indirme ve doğrulama yapılır. Yeni sürüm ayrı bir klasöre kurulur; önceki dosyalar korunur, doğrulanmış yeni sürüm sonraki normal açılışta kullanılır.

```powershell
# Önerili, salt okunur analiz; yönetici gerekmez
.\ClearMemory.ps1 -Analyze

# Sadece bellek durumunu oku; yönetici gerekmez
.\ClearMemory.ps1 -NoMemory -SkipUpdate

# Sadece kullanıcıya ait standart Temp klasörünün önizlemesi
.\ClearMemory.ps1 -NoMemory -PreviewTemp -SkipUpdate

# Normal (yönetici OLMAYAN) PowerShell: en az 7 gün değişmemiş üst seviye dosyaları sil
.\ClearMemory.ps1 -NoMemory -CleanTemp -TempAgeDays 7 -SkipUpdate

# İsteğe bağlı, yalnızca belirli bir ağ sorununu giderirken DNS temizle
.\ClearMemory.ps1 -NoMemory -FlushDns -SkipUpdate

# İsteğe bağlı pano temizliği; sessiz modda yasak
.\ClearMemory.ps1 -NoMemory -ClearClipboard -SkipUpdate

# Gelişmiş bellek işlemleri (yönetici; disk yazımı veya sonraki sayfa hatalarını artırabilir)
.\ClearMemory.ps1 -EmptyWorkingSets -FlushModified -SkipUpdate
```

Temp temizliği yalnızca normal yetkili kullanıcının standart LocalAppData\Temp dizinindeki doğrudan dosyalara uygulanır. Alt dizinler, yeniden ayrıştırma noktaları (junction/symlink dahil), yakın zamanda değiştirilmiş dosyalar ve sistem Temp dizini temizlenmez. Önizleme önerilir. Kullanımdaki, korumalı veya silinemeyen dosyalar başarısız olarak sayılır. Raporlanan baytlar silinen dosyaların mantıksal boyutudur, disk alanı garantisi değildir.

## Doğrulama

`powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests\Test-RAMCleaner.ps1` komutu planı, hata bildirimini, native C# derlemesini ve izole geçici dosya senaryolarını sınar. GitHub PR kontrolleri gerçek sistem belleğini, DNS'i, panoyu veya Görev Zamanlayıcı kayıtlarını değiştirmez. Gerçek native işlem performansı ayrıca kontrollü Windows ortamında ölçülmelidir.

Microsoft kaynakları: [Working Set](https://learn.microsoft.com/en-us/windows/win32/memory/working-set), [RAMMap](https://learn.microsoft.com/en-us/sysinternals/downloads/rammap), [ipconfig](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/ipconfig).

## Lisans

[MIT](LICENSE).
