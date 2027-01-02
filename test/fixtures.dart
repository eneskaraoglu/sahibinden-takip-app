/// Sitenin masaüstü sayfa yapısı örnek alınarak hazırlanmış, içeriği uydurma
/// test sayfaları.
library;

const detailUrl =
    'https://www.sahibinden.com/ilan/vasita-otomobil-skoda-temiz-aile-araci-1234567890/detay';

String detailHtml({
  String price = '865.000 TL',
  String km = '240.000',
  String description = '<p>Araç temizdir.</p><p>Takas olur.<br>Pazarlık payı vardır.</p>',
  List<String> photoKeys = const ['1234567890aaa', '1234567890bbb', '1234567890ccc'],
}) {
  final main = photoKeys
      .map((k) => '<picture class="s-picture"><img class="s-image stdImg" '
          'src="https://i0.shbdn.com/photos/65/53/51/x5_$k.jpg"></picture>')
      .join();
  final thumbs = photoKeys
      .map((k) => '<li><img class="s-image thmbImg" '
          'src="https://i0.shbdn.com/photos/65/53/51/thmb_$k.jpg"></li>')
      .join();
  return '''
<!DOCTYPE html><html><head>
<title>Skoda / Octavia / TEMİZ AİLE ARACI sahibinden.comda - 1234567890</title>
<meta property="og:url" content="$detailUrl">
<script type="application/ld+json">
{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[
 {"@type":"ListItem","item":"https://www.sahibinden.com/kategori/vasita","name":"Vasıta","position":1},
 {"@type":"ListItem","item":"https://www.sahibinden.com/kategori/otomobil","name":"Otomobil","position":2},
 {"@type":"ListItem","item":"https://www.sahibinden.com/skoda","name":"Skoda","position":3}]}
</script>
<script>var messages = {"removed": "Bu ilan yayından kaldırılmıştır"};</script>
</head><body>
<div class="classifiedDetail">
 <div class="classifiedDetailTitle"><h1>TEMİZ AİLE ARACI</h1>
  <ul class="classifiedEvents"><li><a href="#">Favorilerime Ekle</a></li></ul></div>
 <div class="classifiedDetailPhotos">
  <div class="classifiedDetailMainPhoto">$main</div>
  <ul class="classifiedDetailThumbList">$thumbs</ul>
 </div>
 <div class="classifiedInfo">
  <div class="classifiedPrice"><h3 class="classifiedPriceValue"> $price</h3>
   <p id="initialPriceTemplate" class="history-body"></p></div>
  <p class="classifiedLocation">Tekirdağ / Çorlu /
     Önerler Mh.</p>
  <dl class="classifiedInfoList">
   <div class="classifiedInfoItem"><dt>İlan No</dt>
    <dd class="classifiedId" id="classifiedId" data-classifiedid="1234567890">1234567890</dd></div>
   <div class="classifiedInfoItem"><dt>İlan Tarihi</dt><dd> 01 Ocak 2027</dd></div>
   <div class="classifiedInfoItem"><dt>Marka</dt><dd>Skoda</dd></div>
   <div class="classifiedInfoItem"><dt>Seri</dt><dd>Octavia</dd></div>
   <div class="classifiedInfoItem"><dt>Model</dt><dd>1.6 TDI Optimal</dd></div>
   <div class="classifiedInfoItem"><dt>Yıl</dt><dd>2018</dd></div>
   <div class="classifiedInfoItem"><dt>KM</dt><dd>$km</dd></div>
  </dl>
 </div>
 <div class="uiBox"><div id="classifiedDescription" class="uiBoxContainer">$description</div></div>
 <div class="similar">
  <a href="/ilan/vasita-otomobil-baska-ilan-9999999999/detay">
   <img src="https://i0.shbdn.com/photos/11/22/33/lthmb_9999999999zzz.jpg"> 500.000 TL</a>
 </div>
</div></body></html>''';
}

const searchUrl = 'https://www.sahibinden.com/skoda-octavia?pagingOffset=20&a4_max=300000';

const searchHtml = '''
<!DOCTYPE html><html><head><title>Skoda Octavia Fiyatları</title>
<script type="application/ld+json">
[{"@context":"https://schema.org","@type":"Vehicle","brand":{"@type":"brand","name":"Skoda"},
  "name":"TEMİZ AİLE ARACI","sku":"1234567890",
  "image":{"@type":"ImageObject","contentUrl":"https://i0.shbdn.com/photos/65/53/51/x5_1234567890aaa.avif"},
  "offers":{"@type":"Offer","price":"865000","priceCurrency":"TRY",
            "url":"/ilan/vasita-otomobil-skoda-temiz-aile-araci-1234567890/detay"}},
 {"@context":"https://schema.org","@type":"Vehicle","brand":{"@type":"brand","name":"Skoda"},
  "name":"YALNIZCA YAPISAL VERİDE OLAN İLAN","sku":"1234567893",
  "vehicleEngine":{"@type":"EngineSpecification","name":"1.0 TSI "},
  "offers":{"@type":"Offer","price":"1250000","priceCurrency":"TRY",
            "url":"/ilan/vasita-otomobil-skoda-yapisal-1234567893/detay"}}]
</script></head><body>
<table id="searchResultsTable"><tbody>
 <tr data-id="1234567890" data-currency="TL" class="searchResultsItem ">
  <td class="searchResultsLargeThumbnail"><a href="/ilan/vasita-otomobil-skoda-temiz-aile-araci-1234567890/detay">
   <img class="s-image" src="https://i0.shbdn.com/photos/65/53/51/lthmb_1234567890aaa.jpg"></a></td>
  <td class="searchResultsTagAttributeValue"> Skoda</td>
  <td class="searchResultsTagAttributeValue"> Octavia</td>
  <td class="searchResultsTitleValue">
   <a class=" classifiedTitle " title="TEMİZ AİLE ARACI"
      href="/ilan/vasita-otomobil-skoda-temiz-aile-araci-1234567890/detay"> TEMİZ AİLE ARACI</a></td>
  <td class="searchResultsAttributeValue"> 2018</td>
  <td class="searchResultsAttributeValue"> 240.000</td>
  <td class="searchResultsPriceValue"><div class="classified-price-container"><span> 865.000 TL</span></div></td>
  <td class="searchResultsDateValue"><span>01 Ocak</span><br><span>2027</span></td>
  <td class="searchResultsLocationValue"> Tekirdağ<br>Çorlu</td>
 </tr>
 <tr class="searchResultsItem nativeAd classicNativeAd"><td>Reklam 99.000 TL</td></tr>
 <tr data-id="1234567891" data-currency="TL" class="searchResultsItem ">
  <td class="searchResultsTagAttributeValue"> Skoda</td>
  <td class="searchResultsTitleValue">
   <a class="classifiedTitle" href="/ilan/vasita-otomobil-skoda-ikinci-ilan-1234567891/detay"> İKİNCİ İLAN</a></td>
  <td class="searchResultsPriceValue"><span> 1.100.000 TL</span></td>
  <td class="searchResultsLocationValue"> İstanbul<br>Kadıköy</td>
 </tr>
</tbody></table></body></html>''';

/// Yalnızca ilan linkleri ve çevrelerinde fiyat olan, tanınmayan bir liste düzeni.
const genericListHtml = '''
<html><body><ul>
 <li class="card"><a href="/ilan/emlak-konut-kiralik-daire-2000000001/detay" title="Kiralık 2+1 daire">
   <img src="https://i0.shbdn.com/photos/01/02/03/lthmb_2000000001abc.jpg"></a>
   <div class="p">25.000 TL</div></li>
 <li class="card"><a href="/ilan/emlak-konut-satilik-daire-2000000002/detay">Satılık geniş daire</a>
   <span>4.750.000 TL</span></li>
</ul></body></html>''';

const removedHtml = '''
<html><head><title>sahibinden.com</title></head><body>
 <div class="error"><h2>Aradığınız ilan yayında değil.</h2></div>
 <a href="/ilan/vasita-otomobil-baska-ilan-9999999999/detay">Benzer ilan 500.000 TL</a>
</body></html>''';

const challengeHtml = '''
<html><head><title>Bir dakika lütfen</title></head><body>
 <p>Devam etmek için doğrulamayı tamamlayın.</p></body></html>''';

/// Sitenin mobil ilan sayfası yapısı örnek alınarak hazırlanmış sayfa: fiyat
/// özellik listesinin içindedir, açıklama ayrı bir alt sayfadadır, konum
/// parça parça linklerden oluşur.
final mobileDetailHtml = mobileDetail();

const _originalDamage = '''
   <li class="pair-title other-pair">Orijinal</li>
   <li class="selected-damage">Aracın tüm parçaları orijinaldır. Değişen ve boyalı parçası bulunmamaktadır.</li>''';

const paintedDamage = '''
   <li class="pair-title painted-pair">Boyalı</li>
   <li class="selected-damage">Kaput</li>
   <li class="selected-damage">Sol Ön Çamurluk</li>
   <li class="pair-title changed-pair">Değişen</li>
   <li class="selected-damage">Sağ Arka Kapı</li>''';

String mobileDetail({
  String damage = _originalDamage,
  String safety = 'ABS, ESP / VSA, Hava Yastığı (Sürücü), Isofix',
}) =>
    """
<!DOCTYPE html><html><head><title>TEMİZ AİLE ARACI</title>
<link rel="canonical" href="$detailUrl">
<script type="application/ld+json">
{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[
 {"@type":"ListItem","item":"https://www.sahibinden.com/","name":"Ana Sayfa","position":1},
 {"@type":"ListItem","item":"https://www.sahibinden.com/kategori/vasita","name":"Vasıta","position":2},
 {"@type":"ListItem","item":"https://www.sahibinden.com/kategori/otomobil","name":"Otomobil","position":3}]}
</script></head><body>
<h1 class="classified-title">TEMİZ AİLE ARACI</h1>
<ul class="image"><li><picture class="s-picture">
 <source type="image/avif" srcset="https://i0.shbdn.com/photos/65/53/51/x5_1234567890aaa.avif">
 <img class="s-image" src="https://i0.shbdn.com/photos/65/53/51/x5_1234567890aaa.jpg"></picture></li>
 <li><img class="s-image" data-src="https://i0.shbdn.com/photos/65/53/51/x5_1234567890bbb.jpg"></li></ul>
<div class="address">
 <a href="/skoda/tekirdag" track-label="Adres Breadcrumb | Tekirdağ"> Tekirdağ</a> /
 <a href="/skoda/tekirdag-corlu" track-label="Adres Breadcrumb | Çorlu"> Çorlu</a> /
 <a href="/skoda/tekirdag-corlu-merkez" track-label="Adres Breadcrumb | Önerler Mh."> Önerler Mh.</a></div>
<ul class="classified-tabs"><li class="info mui-btn">İlan Bilgileri</li>
 <li class="description mui-btn">Açıklama</li></ul>
<dl class="classified-info-list">
 <div class="classified-info-item"><dt>Fiyat</dt>
  <dd class="price price-with-margin"> 865.000 TL<input id="priceHistoryFlag" type="hidden" value="false">
   <a class="price-history-icon"></a></dd>
  <dd class="classified-info-extra">
   <input type="hidden" id="favoriteClassifiedPrice" value=" 865.000 TL">
   <input type="hidden" id="favoriteClassifiedCurrency" value="TL"></dd></div>
 <div class="classified-info-item"><dt>İlan Tarihi</dt><dd>01 Ocak 2027</dd></div>
 <div class="classified-info-item"><dt>İlan No</dt><dd class="classifiedId" id="classifiedId">1234567890</dd></div>
 <div class="classified-info-item"><dt>Marka</dt><dd>Skoda</dd></div>
 <div class="classified-info-item"><dt>Seri</dt><dd>Octavia</dd></div>
 <div class="classified-info-item"><dt>Model</dt><dd>1.6 TDI Optimal</dd></div>
 <div class="classified-info-item"><dt> Yıl</dt><dd class="">2018</dd></div>
 <div class="classified-info-item"><dt> KM</dt><dd class="">240.000</dd></div>
 <div class="classified-info-item"><dt> Takas</dt><dd class="">Evet</dd></div>
</dl>
<div class="detail-group-specification"><span>BOYA, DEĞİŞEN VE EKSPERTİZ BİLGİSİ</span></div>
<div class="detail-group-container"><div class="car-parts"> </div>
 <div class="car-damage-info-list"><ul>$damage
 </ul></div></div>
<div class="detail-group-specification"><span> DONANIM BİLGİLERİ</span></div>
<div class="detail-group-container">
 <ul class="detail-group"><li><h3> Güvenlik</h3><span> $safety</span></li></ul>
 <ul class="detail-group"><li><h3> Multimedya</h3><span> Android Auto, Apple CarPlay</span></li></ul>
</div>
<ul class="tech"><li class="equipment-spec-list"><strong> Klima</strong><span class="checkmark"></span></li></ul>
<p class="description">Yapay zeka ile fotoğraflar hazırlanıyor.</p>
<section><div class="bottom-sheet-dialog-content" id="descriptionBottomSheet">
 Araç temizdir.<br><br>Takas olur.<br>Pazarlık payı vardır.</div></section>
<div class="similar"><a href="/ilan/vasita-otomobil-baska-ilan-9999999999/detay">
 <img src="https://i0.shbdn.com/photos/11/22/33/lthmb_9999999999zzz.jpg"> 500.000 TL</a></div>
</body></html>""";

const priceHistoryUrl = 'https://banaozel.sahibinden.com/ilanlarim/tarihce/1234567890?s=cd';

/// Sitenin "Fiyat Tarihçesi" sayfası örnek alınarak hazırlanmış sayfa. İlk ve
/// son satırda tarih bir etiketin altında, aradakilerde tek başınadır.
/// [rows] boşsa ilan favorilerde değildir: tablo hiç çizilmez.
String priceHistoryHtml(List<(String date, String price)> rows) {
  String row(int i) {
    final (date, price) = rows[i];
    final label = i == 0
        ? '<span>Favoriye Eklendiğindeki Fiyat</span><p class="inner-date">$date</p>'
        : i == rows.length - 1
            ? '<span>Son Güncelleme</span><p class="inner-date">$date</p>'
            : '<span>$date</span>';
    return '<tr><td>$label</td><td class="price-col"><div class="price-col-wrapper">'
        '<span class="price"> $price</span><efes-icon><i class="icon"></i></efes-icon></div></td></tr>';
  }

  final table = rows.isEmpty
      ? ''
      : '<table class="history-table"><thead><tr><th>Tarih</th><th>Fiyat</th></tr></thead>'
          '<tbody>${[for (var i = 0; i < rows.length; i++) row(i)].join()}</tbody></table>';
  final first = rows.isEmpty ? '01 Ocak 1970' : rows.first.$1;
  return """
<html lang="tr"><head><title>Fiyat Tarihçesi</title></head><body>
<main><efes-my-favorite-price-history><div class="price-history-wrapper"><efes-price-history-summary>
<div class="price-history-top-section">
 <ul class="price-history-summary">
  <li class="price-history-summary-item"><p class="history-header">$first Fiyatı</p><p class="history-body"> 1.750.000 TL </p></li>
  <li class="price-history-summary-item last-price"><p class="history-header">Şu Anki Fiyatı</p><p class="history-body"> 1.720.000 TL </p></li>
 </ul>
</div>
$table
</efes-price-history-summary></div></efes-my-favorite-price-history></main>
<footer><a href="/ilan/vasita-otomobil-baska-bir-ilan-1999999999/detay">Başka ilan 500.000 TL</a></footer>
</body></html>""";
}

/// Paylaşılan favori listesi sayfası örnek alınarak hazırlanmış sayfa: her
/// satırda başlık, kategori yolu ve fiyat (iki kez: mobil ve masaüstü) var.
const favoriteListHtml = """
<html lang="tr"><head><title>Favori İlanlar</title></head><body>
<div class="favorite-classifieds"><h1>Araba</h1>
<table>
 <thead><tr><td width="130"></td><td class="align-left">İlan Başlığı</td><td width="140">Fiyat</td><td width="140"></td></tr></thead>
 <tbody>
  <tr class="active" data-id="1351889052">
   <td class="align-top"><a class="classified-img" target="_blank" href="/ilan/vasita-arazi-suv-pickup-opel-2025-opel-frontera-1351889052/detay"><img src="https://i0.shbdn.com/photos/88/90/52/thmb_1351889052teh.jpg"></a></td>
   <td class="align-left"><a class="classified-title" target="_blank" href="/ilan/vasita-arazi-suv-pickup-opel-2025-opel-frontera-1351889052/detay">2025 OPEL FRONTERA 1.2 HYBRİD GS</a>
    <ul class="breadcrumb"><li>Vasıta</li><li>Arazi, SUV &amp; Pickup</li><li>Opel</li><li>Frontera</li><li>1.2 T</li><li>GS</li></ul>
    <div class="mobile-only disable"><p class="classified-status">Yayında</p><p class="price">1.695.000<span> TL</span></p></div></td>
   <td><p class="price">1.695.000<span> TL</span></p></td><td><p class="classified-status">Yayında</p></td>
  </tr>
  <tr class="active" data-id="1359637517">
   <td class="align-top"><a class="classified-img" target="_blank" href="/ilan/vasita-otomobil-audi-hatasiz-boyasiz-1359637517/detay"><img src="https://i0.shbdn.com/photos/63/75/17/thmb_1359637517abc.jpg"></a></td>
   <td class="align-left"><a class="classified-title" target="_blank" href="/ilan/vasita-otomobil-audi-hatasiz-boyasiz-1359637517/detay">HATASIZ BOYASIZ</a>
    <ul class="breadcrumb"><li>Vasıta</li><li>Otomobil</li><li>Audi</li><li>A3</li><li>A3 Sportback</li><li>30 TDI</li><li>Sport</li></ul>
    <div class="mobile-only disable"><p class="classified-status">Yayında</p><p class="price">1.795.000<span> TL</span></p></div></td>
   <td><p class="price">1.795.000<span> TL</span></p></td><td><p class="classified-status">Yayında</p></td>
  </tr>
 </tbody>
</table></div>
</body></html>""";

/// Mobil arama sonucu sayfası örnek alınarak hazırlanmış sayfa: satırda
/// başlık, fiyat, il/ilçe ve kategori yolu; km ve renk yapısal veride.
const mobileSearchHtml = """
<html lang="tr"><head><title>Opel Grandland Fiyatları &amp; Modelleri sahibinden.com'da</title>
<script type="application/ld+json">
[{"@context":"https://schema.org","@type":"Vehicle","brand":{"@type":"brand","name":"Opel"},"color":"Beyaz",
  "description":"Opel / Grandland / 1.2 T / Edition / İLK ELDEN GARANTİLİ sahibinden.comda - 1359708354",
  "mileageFromOdometer":[{"@type":"QuantitativeValue","unitCode":"KMH","value":"24229"}],
  "name":"İLK ELDEN GARANTİLİ CAM TAVAN CARPLAY",
  "offers":{"@type":"Offer","price":"1989900","priceCurrency":"TRY","url":"/ilan/vasita-arazi-suv-pickup-opel-ilk-elden-garantili-1359708354/detay"},
  "sku":"1359708354","vehicleEngine":{"@type":"EngineSpecification","name":"1.2 T"},"vehicleTransmission":"Otomatik"},
 {"@context":"https://schema.org","@type":"Vehicle","brand":{"@type":"brand","name":"Opel"},"color":"",
  "mileageFromOdometer":[{"@type":"QuantitativeValue","unitCode":"KMH","value":"111000"}],
  "name":"YENİ KASA Opel Grandland",
  "offers":{"@type":"Offer","price":"1900000","priceCurrency":"TRY","url":"/ilan/vasita-arazi-suv-pickup-opel-yeni-kasa-1358271046/detay"},
  "sku":"1358271046","vehicleTransmission":"Otomatik"}]
</script></head><body>
<ul class="search-results">
 <li data-id="1359708354" class="search-result-item searchResultsRowClass has-store-badge">
  <a s-click="generateEdrAndRedirect('/ilan/vasita-arazi-suv-pickup-opel-ilk-elden-garantili-1359708354/detay', '[CategoryBreadcrumb{id=3517, label=Vasıta}, CategoryBreadcrumb{id=3531, label=Arazi, SUV &amp; Pickup}, CategoryBreadcrumb{id=5034, label=Opel}, CategoryBreadcrumb{id=248727, label=Grandland}, CategoryBreadcrumb{id=248728, label=1.2 T}, CategoryBreadcrumb{id=248730, label=Edition}]')"
     data-classified-id="1359708354" href="/ilan/vasita-arazi-suv-pickup-opel-ilk-elden-garantili-1359708354/detay" class="search-classified-link mui-btn">
   <div class="thumb"><picture class="s-picture"><img class="s-image" src="https://image5.sahibinden.com/photos/70/83/54/thmb_1359708354d6d.jpg"></picture></div>
   <h2 class="item-title">
        İLK ELDEN GARANTİLİ CAM TAVAN CARPL&shy;AY</h2>
   <div class="badge"><img src="https://sm.shbdn.com/assets/common/store/badge/vehiclePremium.png" alt="Rozet"></div>
   <div class="item-price"><span> 1.989.900 TL</span></div>
   <div class="item-container"><h4 class="item-location">
        İstanbul, Ataşehir</h4></div>
  </a>
 </li>
 <li class="search-result-item native-ad"><a href="https://ornek.com">Reklam 99.000 TL</a></li>
 <li data-id="846823165" class="search-result-item searchResultsRowClass searchResultsPromoSuper">
  <a href="/ilan/vasita-arazi-suv-pickup-opel-gorunmeyen-satir-846823165/detay" class="search-classified-link mui-btn">
   <div class="thumb"></div>
   <h2 class="item-title">Ekranda Görünmeyen Satır Opel Benzin Otomatik</h2>
   <h5 class="item-price"> 1.649.900 TL</h5>
   <div class="item-container"><h4 class="item-location">Trabzon<br>Yomra</h4></div>
  </a>
 </li>
 <li data-id="1358271046" class="search-result-item searchResultsRowClass">
  <a s-click="generateEdrAndRedirect('/ilan/vasita-arazi-suv-pickup-opel-yeni-kasa-1358271046/detay', '[CategoryBreadcrumb{id=3517, label=Vasıta}, CategoryBreadcrumb{id=3531, label=Arazi, SUV &amp; Pickup}, CategoryBreadcrumb{id=5034, label=Opel}, CategoryBreadcrumb{id=248727, label=Grandland}, CategoryBreadcrumb{id=248728, label=1.2 T}, CategoryBreadcrumb{id=251965, label=GS}]')"
     href="/ilan/vasita-arazi-suv-pickup-opel-yeni-kasa-1358271046/detay" class="search-classified-link mui-btn">
   <h2 class="item-title">YENİ KASA Opel Grandland</h2>
   <div class="item-price"><span> 1.900.000 TL</span></div>
   <div class="item-container"><h4 class="item-location">Balıkesir, Havran</h4></div>
  </a>
 </li>
</ul></body></html>""";

/// Masaüstü arama tablosu, sütun başlıklarıyla: değerler başlıklarla sıradan eşleşir.
const desktopSearchHtml = """
<html><head><title>Arazi, SUV &amp; Pickup Fiyatları</title></head><body>
<table id="searchResultsTable">
 <thead><tr>
  <td class="searchResultsFirstColumn"></td><td>Marka</td><td>Seri</td><td>Model</td>
  <td class="searchResultsTitleFullWidth">İlan Başlığı</td><td><a title="Sıralama değiştir">Yıl</a></td><td>KM</td>
  <td class="searchResultsPriceHeader">Fiyat</td><td class="searchResultsDateHeader">İlan Tarihi</td>
  <td class="searchResultsLastColumn searchResultsLocationHeader">İl / İlçe</td><td class="searchResultsIgnoredColumn"></td>
 </tr></thead>
 <tbody>
  <tr data-id="1350000001" class="searchResultsItem">
   <td class="searchResultsLargeThumbnail"><a href="/ilan/vasita-arazi-suv-pickup-chery-boyasiz-1350000001/detay"><img src="https://i0.shbdn.com/photos/00/00/01/lthmb_1350000001abc.jpg"></a></td>
   <td class="searchResultsTagAttributeValue"> Chery</td>
   <td class="searchResultsTagAttributeValue"> Tiggo 7 Pro</td>
   <td class="searchResultsTagAttributeValue"> 1.6 T-GDI</td>
   <td class="searchResultsTitleValue"><a class="classifiedTitle" href="/ilan/vasita-arazi-suv-pickup-chery-boyasiz-1350000001/detay"> 2024 ÇIKIŞLI CHERY BOYASIZ</a></td>
   <td class="searchResultsAttributeValue"> 2023</td>
   <td class="searchResultsAttributeValue"> 75.000</td>
   <td class="searchResultsPriceValue"><div><span> 1.659.901 TL</span></div></td>
   <td class="searchResultsDateValue"><span>02 Ocak</span><br><span>2027</span></td>
   <td class="searchResultsLocationValue"> Antalya<br>Muratpaşa</td>
   <td class="ignore-me"></td>
  </tr>
 </tbody>
</table></body></html>""";

const homeDetailUrl = 'https://www.sahibinden.com/ilan/emlak-konut-satilik-ferah-3-plus1-daire-1357895494/detay';

/// Mobil emlak ilanı sayfası örnek alınarak hazırlanmış sayfa: özellik listesi
/// araçlarla aynı yapıdadır, "ÖZELLİKLER" başlığı altında gruplar vardır.
String homeDetail({String price = '6.000.000 TL', String facade = 'Batı, Doğu, Güney'}) => """
<!DOCTYPE html><html><head><title>FERAH 3+1 DAİRE</title>
<link rel="canonical" href="$homeDetailUrl">
<script type="application/ld+json">
{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[
 {"@type":"ListItem","item":"https://www.sahibinden.com/","name":"Ana Sayfa","position":1},
 {"@type":"ListItem","item":"https://www.sahibinden.com/kategori/emlak","name":"Emlak","position":2},
 {"@type":"ListItem","item":"https://www.sahibinden.com/emlak-konut","name":"Konut","position":3},
 {"@type":"ListItem","item":"https://www.sahibinden.com/satilik","name":"Satılık","position":4},
 {"@type":"ListItem","item":"https://www.sahibinden.com/satilik-daire","name":"Daire","position":5}]}
</script></head><body>
<h1 class="classified-title">FERAH 3+1 DAİRE</h1>
<ul class="image"><li><img class="s-image" src="https://i0.shbdn.com/photos/89/54/94/x5_1357895494shz.jpg"></li></ul>
<a class="favorite icon" ng-init="isFavorited=false;ifs=false;classifiedId=1357895494"></a>
<div class="address">
 <a href="/satilik-daire/ankara" track-label="Adres Breadcrumb | Ankara"> Ankara</a> /
 <a href="/satilik-daire/ankara-cankaya" track-label="Adres Breadcrumb | Çankaya"> Çankaya</a> /
 <a href="/satilik-daire/ankara-cankaya-tinaztepe" track-label="Adres Breadcrumb | Tınaztepe Mh."> Tınaztepe Mh.</a></div>
<dl class="classified-info-list">
 <div class="classified-info-item"><dt>Fiyat</dt><dd class="price"> $price</dd>
  <dd class="classified-info-extra"><input type="hidden" id="favoriteClassifiedPrice" value=" $price"></dd></div>
 <div class="classified-info-item"><dt>İlan Tarihi</dt><dd>01 Ocak 2027</dd></div>
 <div class="classified-info-item"><dt>İlan No</dt><dd class="classifiedId" id="classifiedId">1357895494</dd></div>
 <div class="classified-info-item"><dt>Emlak Tipi</dt><dd>Satılık Daire</dd></div>
 <div class="classified-info-item"><dt>m² (Brüt)</dt><dd>110</dd></div>
 <div class="classified-info-item"><dt>m² (Net)</dt><dd>100</dd></div>
 <div class="classified-info-item"><dt>Oda Sayısı</dt><dd>3+1</dd></div>
 <div class="classified-info-item"><dt>Bina Yaşı</dt><dd>26-30 arası</dd></div>
 <div class="classified-info-item"><dt>Bulunduğu Kat</dt><dd>2</dd></div>
 <div class="classified-info-item"><dt>Tapu Durumu</dt><dd>Kat Mülkiyetli</dd></div>
</dl>
<div class="detail-group-specification"><span> ÖZELLİKLER</span></div>
<div class="detail-group-container">
 <ul class="detail-group"><li><h3> Konut Tipi</h3><span class="no-data">Belirtilmemiş</span></li></ul>
 <ul class="detail-group"><li><h3> Cephe</h3><span> $facade</span></li></ul>
 <ul class="detail-group"><li><h3> Ulaşım</h3><span> Anayol, Metro, Otobüs Durağı</span></li></ul>
</div>
<div id="descriptionBottomSheet"><p>Masrafsız, ferah daire.</p></div>
</body></html>""";

/// Mobil emlak arama listesi: oda sayısı ve m² yapısal veridedir; ilanın
/// adresi teklifin değil ilanın üzerinde durur.
const homeSearchHtml = """
<html lang="tr"><head><title>Çankaya Satılık Daire İlanları</title>
<script type="application/ld+json">
[{"@context":"https://schema.org/","@type":["SingleFamilyResidence","Product"],"name":"FERAH 3+1 DAİRE","numberOfRooms":"3+1",
  "address":{"@type":"PostalAddress","addressLocality":"Çankaya","addressRegion":"Ankara"},
  "floorSize":{"@type":"QuantitativeValue","value":"110"},
  "url":"/ilan/emlak-konut-satilik-ferah-3-plus1-daire-1357895494/detay",
  "photo":"https://i0.shbdn.com/photos/89/54/94/x5_1357895494shz.avif",
  "offers":{"@type":"Offer","price":"6000000","priceCurrency":"TRY","availability":"https://schema.org/InStock"}}]
</script></head><body>
<ul class="search-results">
 <li data-id="1357895494" class="search-result-item searchResultsRowClass">
  <a s-click="generateEdrAndRedirect('/ilan/emlak-konut-satilik-ferah-3-plus1-daire-1357895494/detay', '[CategoryBreadcrumb{id=3518, label=Emlak}, CategoryBreadcrumb{id=3613, label=Konut}, CategoryBreadcrumb{id=16623, label=Satılık}, CategoryBreadcrumb{id=16633, label=Daire}]')"
     href="/ilan/emlak-konut-satilik-ferah-3-plus1-daire-1357895494/detay" class="search-classified-link mui-btn">
   <div class="thumb"></div>
   <h2 class="item-title">FERAH 3+1 DAİRE</h2>
   <div class="item-price"><span> 6.000.000 TL</span></div>
   <div class="item-container"><h4 class="item-location">Ankara, Çankaya</h4></div>
  </a>
 </li>
</ul></body></html>""";
