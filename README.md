# RAMCleaner

Windows 10 ve 11 için sıfır bağımlılıkla çalışan açık kaynaklı bellek bakım aracı. Windows ile gelen PowerShell 5.1 ve yerel API'leri kullanır.

## Kullanım

**v1.6.0 kaynak kodu**: Varsayılan işlem yalnızca Standby List temizliğidir. DNS, pano, geçici dosyalar, çalışma kümeleri ve Modified List kendiliğinden değiştirilmez. Başarı, Windows'un işlemi kabul ettiğini ifade eder; daha yüksek FPS veya sistem hızını garanti etmez. Windows normalde bekleme belleğini gerektiğinde yeniden kullanır; temizlemek önbellek isabetlerini azaltabilir. Sorununuz yoksa düzenli bellek temizliği gerekli değildir.

- Kararlı paketleri [GitHub Releases](https://github.com/brsbrkctn/RAMCleaner/releases) sayfasından indirin ve ZIP dosyasını çıkarın. v1.6.0 bu kaynak değişiklikleri yayınlandığında paketlenecektir; repodaki eski ZIP ve mevcut release kendiliğinden güncellenmez.
- `RAM_Temizle.bat`: yönetici izni isteyerek standart görünümü açar.
- `CreateDesktopShortcut.bat`: yönetici yetkili masaüstü kısayolu oluşturur.
- `RAM_Temizle.bat --silent`: Standby List işlemi ve kısa masaüstü bildirimi.
- `RAM_Temizle.bat --dry-run`: UAC, ağ isteği ya da temizlik olmadan yalnızca işlem planını gösterir.
- `OtoTemizle_Kur.bat`: mevcut görev varsa yeniler, yalnızca görevi oluşturan yönetici kullanıcının oturumu açıldığında Standby işlemi yapar. Kaldırmak için `OtoTemizle_Kaldir.bat`. Eski kurulumları güncel dosyalarla yeniden kurun. Görevin Son Çalıştırma Sonucu alanı 0 (başarı), 1 (işlem hatası), 2 (geçersiz seçenek) kodlarını gösterir. Görev oluşturma gerçek bellek temizliğinin başarılı olduğunu garanti etmez; dosyalar taşınırsa görevi yeniden kurun. Güvendiğiniz ayrı bir klasörden çalıştırın; yönetici yetkili görev o klasördeki betiği çalıştırır.

### Gelişmiş seçenekler

Komutları betiğin klasöründeki Windows PowerShell 5.1 üzerinden çalıştırın. Bellek işlemleri yönetici izni gerektirir. `-SkipUpdate` çevrimiçi sürüm bildirimini kapatır. Güncelleme denetimi yalnızca yeni sürümü bildirir; hiçbir dosya indirmez, değiştirmez veya çalıştırmaz.

```powershell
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
