#!/bin/bash
# Cebim testleri (macOS'ta, yap.sh'tan sonra). Gerçek iPhone yok: sahte telefon klasörüyle denenir.
set -uo pipefail
cd "$(dirname "$0")"
APP="$PWD/build/Cebim.app"
BIN="$APP/Contents/MacOS/Cebim"
EKRAN="$PWD/build/ekran"; mkdir -p "$EKRAN"
HATA=0
kontrol() { if eval "$2"; then echo "GEÇTİ: $1"; else echo "KALDI: $1"; HATA=1; fi; }
bilgi() { "$BIN" --test bilgi "$1"; }

echo "--- Paket"
lipo -archs "$BIN"
kontrol "iki mimari (Intel + Apple Silicon)" "lipo -archs '$BIN' | grep -q x86_64 && lipo -archs '$BIN' | grep -q arm64"
kontrol "imza geçerli" "codesign --verify --strict '$APP'"
swift araclar/ikon_bak.swift "$APP" "$EKRAN/ikon.png" | tee "$EKRAN/ikon.txt"
kontrol "ikonun köşeleri şeffaf, ortası dolu" "grep -q kose-seffaf=evet '$EKRAN/ikon.txt'"
kontrol "eski macOS ikonu (.icns) var" "[ -s '$APP/Contents/Resources/AppIcon.icns' ]"

ORN=$(mktemp -d)/telefon
swift araclar/ornek_yap.swift "$ORN" || { echo "KALDI: örnek dosyalar üretilemedi"; HATA=1; }
ls -la "$ORN"

echo "--- Ekran fotoğrafı kararı"
for f in IMG_1011.PNG IMG_1012.PNG IMG_1013.HEIC IMG_1014.PNG; do
  kontrol "$f ekran fotoğrafı" "[ \"\$('$BIN' --test ss '$ORN/$f')\" = evet ]"
done
for f in IMG_1001.HEIC IMG_1009.JPG IMG_1010.HEIC IMG_1015.PNG; do
  kontrol "$f ekran fotoğrafı değil" "[ \"\$('$BIN' --test ss '$ORN/$f')\" = hayir ]"
done
echo "  PNG içine yazılan EXIF yorumu: $(bilgi "$ORN/IMG_1011.PNG")"

echo "--- JPG yapma"
OUT=$(mktemp -d)/cikti
J=$("$BIN" --test donustur "$ORN/IMG_1001.HEIC" "$OUT" 1765000000); echo "  $J: $(bilgi "$J")"
kontrol "HEIC -> .jpg" "[ \"\$(basename '$J')\" = IMG_1001.jpg ]"
kontrol "bicim jpeg" "bilgi '$J' | grep -q 'bicim=public.jpeg'"
kontrol "boyut aynı (küçültme yok)" "bilgi '$J' | grep -q 'gen=1200 yuk=900'"
kontrol "kamera bilgisi korunur" "bilgi '$J' | grep -q 'marka=Apple'"
kontrol "konum korunur" "bilgi '$J' | grep -q 'gps=40.99'"
kontrol "çekim tarihi korunur" "bilgi '$J' | grep -q 'tarih=2026:12:10'"
kontrol "dosya tarihi fotoğrafın tarihi" "[ \"\$(stat -f %m '$J')\" = 1765000000 ]"
K=$(stat -f %z "$J"); echo "  jpg boyutu: $K bayt"
sips -s format jpeg -s formatOptions 50 "$ORN/IMG_1001.HEIC" --out /tmp/q50.jpg >/dev/null; K50=$(stat -f %z /tmp/q50.jpg); echo "  %50 kalite: $K50 bayt"
kontrol "yüksek kalite (orta kaliteden en az 1,4 kat büyük)" "[ $K -gt \$((K50 * 14 / 10)) ]"
J=$("$BIN" --test donustur "$ORN/IMG_1003.HEIC" "$OUT")
kontrol "döndürme bilgisi korunur" "bilgi '$J' | grep -q 'yon=6'"
J=$("$BIN" --test donustur "$ORN/IMG_1009.JPG" "$OUT")
kontrol "JPG olduğu gibi kopyalanır" "cmp -s '$J' '$ORN/IMG_1009.JPG'"
J=$("$BIN" --test donustur "$ORN/IMG_1016.MOV" "$OUT")
kontrol "video olduğu gibi kopyalanır" "cmp -s '$J' '$ORN/IMG_1016.MOV'"
J=$("$BIN" --test donustur "$ORN/IMG_1015.PNG" "$OUT"); echo "  saydam: $(bilgi "$J")"
kontrol "saydam PNG -> beyaz zeminli JPG" "bilgi '$J' | grep -q 'saydam=false' && bilgi '$J' | grep -q 'kose=255,255,255'"
J=$("$BIN" --test donustur "$ORN/IMG_1011.PNG" "$OUT")
kontrol "ekran fotoğrafı PNG -> JPG" "bilgi '$J' | grep -q 'bicim=public.jpeg gen=1179 yuk=2556'"
J=$("$BIN" --test donustur "$ORN/IMG_1001.HEIC" "$OUT")
kontrol "üstüne yazmaz ('IMG_1001 2.jpg')" "[ \"\$(basename '$J')\" = 'IMG_1001 2.jpg' ]"

# --- Arayüz
LOG=""; PID=""
baslat() { LOG=$(mktemp); env CEBIM_TEST_LOG="$LOG" "$@" "$BIN" >/dev/null 2>&1 & PID=$!; }
bekle() { for i in $(seq 1 ${2:-150}); do grep -q -- "$1" "$LOG" 2>/dev/null && return 0; sleep 0.1; done; echo "  (beklenen yok: $1)"; return 1; }
cek() { screencapture -x "$EKRAN/$1.png" || echo "  ekran görüntüsü alınamadı: $1"; }
bitir() { for i in $(seq 1 50); do kill -0 $PID 2>/dev/null || return 0; sleep 0.1; done; kill $PID 2>/dev/null; echo "  (kendisi kapanmadı)"; return 1; }

ortala() { python3 -c "import sys,re; d={k:float(v) for k,v in re.findall(r'(\w+)=([-\d.]+)', sys.argv[1])}; ok=abs(d['sol']-d['sag'])<=1.5 and d['ust']>=30 and d['alt']>=20; ok=ok and (('yuzdeSol' not in d) or abs(d['yuzdeSol']-d['yuzdeSag'])<=1.5); sys.exit(0 if ok else 1)" "$1"; }

# "test.sh sekme" yalnız bu bölümü çalıştırır (CI'da diğer testlerle yan yana)
if [ "${1:-}" = sekme ]; then
echo "--- Yer aç: silmeden sonra diğer sekmeler (gerçek fare tıklamasıyla)"
H=$("$BIN" --test yerhiz 20000); HS=$?; echo "  $H"
kontrol "20.000 fotoğrafta kopya araması pencereyi dondurmuyor, sonuç aynı" "[ $HS = 0 ]"
# Her sekmeyle başlayıp hepsini boşalt: seç, sil, sıradaki sekmeye tıkla. Kopya ve benzerde seçim hazır gelir.
sekme() { case $1 in video|bulanik) echo "tikla:$1;tikla:hepsi;tikla:sil";; *) echo "tikla:$1;tikla:sil";; esac; }
yersira() { # ad, sıra...
  local ad=$1 A="bolum:yer;bekle:0.5" t; shift
  for t in "$@"; do A="$A;$(sekme $t)"; done
  for t in "$@"; do A="$A;tikla:$t"; done
  YT=$(mktemp -d)/tel; cp -Rp "$ORN" "$YT"
  baslat CEBIM_DEMO="$YT" CEBIM_TEST="$A;cik"
  bekle "adim:cik" 1500
  kontrol "$ad ile başlayan sıra kapandı" "bitir"
  grep -E 'tik:|silindi|soru:' "$LOG" | sed 's/^/    /'
  kontrol "$ad ile başlayınca: 4 sekme de silmeden sonra açılıyor" "[ \$(grep -c 'tik:.*=acildi' '$LOG') = 8 ] && ! grep -q ACILMADI '$LOG'"
  kontrol "$ad ile başlayınca: her sekmede seçip silinebiliyor" "[ \$(grep -c 'silindi:[1-9]' '$LOG') = 4 ] && [ \$(tail -r '$LOG' | grep 'tik:.*=acildi' | head -4 | grep -c 'liste=0') = 4 ]"
}
yersira kopya kopya bulanik benzer video
yersira video video kopya benzer bulanik
yersira benzer benzer bulanik video kopya
yersira bulanik bulanik video kopya benzer

# Vazgeçince ve telefon bir kısmını silmeyince
YT=$(mktemp -d)/tel; cp -Rp "$ORN" "$YT"
baslat CEBIM_DEMO="$YT" CEBIM_DEMO_SILINEMEZ=IMG_1023.JPG CEBIM_TEST="bolum:yer;bekle:0.5;tikla:kopya;tikla:sil-vazgec;tikla:bulanik;tikla:hepsi;tikla:sil;tikla:benzer;tikla:sil;tikla:video;tikla:bulanik;cik"
bekle "adim:cik" 1500
kontrol "vazgeçme ve kısmi silme sırası kapandı" "bitir"
grep -E 'tik:|silindi|soru:|vazgec|bilgi:' "$LOG" | sed 's/^/    /'
kontrol "vazgeçince ve bir kısmı silinemeyince de sekmeler açılıyor" "grep -q vazgecildi '$LOG' && [ \$(grep -c 'tik:.*=acildi' '$LOG') = 5 ] && ! grep -q ACILMADI '$LOG' && [ \$(grep -c 'silindi:1$' '$LOG') = 2 ] && [ -e '$YT/IMG_1023.JPG' ] && tail -r '$LOG' | grep -m1 'tik:bulanik' | grep -q 'liste=1'"
exit $HATA
fi

# "test.sh yedek" yalnız paket, dönüştürme ve yedek bölümlerini çalıştırır
if [ "${1:-}" != yedek ]; then
echo "--- Telefon bilgisi"
kontrol "MobileDevice altyapısı açılıyor" "[ \"\$('$BIN' --test md)\" = var ]"
P=$("$BIN" --test pil); echo "  $P"
kontrol "pil sağlığı hesabı" "[ '$P' = 'a=89/412 b=98/88 c=-1/-1' ]"
M=$("$BIN" --test model); echo "  $M"
kontrol "model adı, kapasite, boyut yazımı" "[ '$M' = 'iPhone 15 Pro|iPhone 17 Pro Max|iPhone|256|69 GB|850 MB' ]"

echo "--- Pil ayrıntısı ve parça karşılaştırma"
D=$("$BIN" --test pildetay); echo "  $D"
kontrol "pil ayrıntısı (sağlık, döngü, kapasite, sıcaklık, öngörülen döngü, yorumlar)" "[ '$D' = '93|233|3561|3301|30.5|1000|500|1000|Pil çok iyi durumda|Pil yıpranmaya başladı|Pili değiştirme zamanı geldi|Bu iPhone pil sağlığını göstermiyor' ]"
kontrol "three.js sıvı dosyası pakette" "[ -s '$APP/Contents/Resources/sivi.html' ] && grep -q 'hareketAzalt' '$APP/Contents/Resources/sivi.html'"

fi

echo "--- Yedekten aktarma (sahte yedeklerle)"
YK=$(mktemp -d)/Backup; mkdir -p "$YK"; AK=$(mktemp -d)
kontrol "şifresiz sahte yedek" "[ \"\$('$BIN' --test yedekyap '$YK' SIFRESIZ-1)\" = tamam ]"
kontrol "şifreli sahte yedek" "[ \"\$('$BIN' --test yedekyap '$YK' SIFRELI-1 gizli42)\" = tamam ]"
for k in SIFRESIZ-1 SIFRELI-1; do
  S=""; [ $k = SIFRELI-1 ] && S=gizli42
  for tur in rehber mesajlar whatsapp sesli arama; do
    R=$("$BIN" --test aktar "$YK" $k $tur "$AK/$k/$tur" $S); echo "  $k $tur: $R"
  done
done
kontrol "rehber: 3 kişi, adlar ve numaralar .vcf'de" "grep -q 'FN:Ayşe Yılmaz' '$AK/SIFRESIZ-1/rehber/Rehber.vcf' && grep -q 'TEL;TYPE=CELL:0533 444 55 66' '$AK/SIFRESIZ-1/rehber/Rehber.vcf' && grep -q 'FN:Kadıköy Fırını' '$AK/SIFRELI-1/rehber/Rehber.vcf'"
kontrol "mesajlar: rehberdeki ad, düz metin, iOS 16 metni ve fotoğraf" "grep -q 'Ayşe Yılmaz' '$AK/SIFRESIZ-1/mesajlar/index.html' && grep -rq 'toplantı kaçta' '$AK/SIFRESIZ-1/mesajlar/' && grep -rq 'Akşam görüşürüz' '$AK/SIFRELI-1/mesajlar/' && ls '$AK/SIFRELI-1/mesajlar/ekler/' | grep -q 'IMG_0001.jpeg'"
kontrol "WhatsApp: iki sohbet, grup üyesi adı, fotoğraf" "grep -q 'Annem' '$AK/SIFRELI-1/whatsapp/index.html' && grep -q 'Ajans Ekibi' '$AK/SIFRESIZ-1/whatsapp/index.html' && grep -rq '>Mehmet<' '$AK/SIFRESIZ-1/whatsapp/' && ls '$AK/SIFRESIZ-1/whatsapp/ekler/' | grep -q foto1.jpg && cmp -s \"\$(ls '$AK/SIFRELI-1/whatsapp/ekler/'* | head -1)\" \"\$(ls '$AK/SIFRESIZ-1/whatsapp/ekler/'* | head -1)\""
kontrol "sesli not: tarih ve adıyla, içerik aynı" "[ -f '$AK/SIFRELI-1/sesli/2026-12-15 10.15 Müşteri toplantısı.m4a' ] && [ \"\$(stat -f %z '$AK/SIFRELI-1/sesli/2026-12-15 10.15 Müşteri toplantısı.m4a')\" = 4000 ]"
kontrol "arama geçmişi: şifreli yedekten Excel, kişi adıyla" "unzip -p '$AK/SIFRELI-1/arama/Arama geçmişi.xlsx' xl/worksheets/sheet1.xml | grep -q 'Ayşe Yılmaz' && unzip -p '$AK/SIFRELI-1/arama/Arama geçmişi.xlsx' xl/worksheets/sheet1.xml | grep -q 'Cevapsız'"
kontrol "arama geçmişi: şifresiz yedekte olmadığını söylüyor" "{ '$BIN' --test aktar '$YK' SIFRESIZ-1 arama '$AK/x' || true; } | grep -q 'şifreli yedekte'"
kontrol "yanlış şifre: açıkça söylüyor" "{ '$BIN' --test aktar '$YK' SIFRELI-1 rehber '$AK/y' yanlis || true; } | grep -q 'şifresi yanlış'"

echo "--- Yedek listesi (Apple'ın aracı Info.plist yazmaz)"
YL=$(mktemp -d)/Backup; mkdir -p "$YL"
"$BIN" --test yedekyap "$YL" ARACLA-1 >/dev/null; CEBIM_SAHTE_INFO=1 "$BIN" --test yedekyap "$YL" FINDER-1 >/dev/null
CEBIM_SAHTE_DURUM=uploading "$BIN" --test yedekyap "$YL" YARIM-1 >/dev/null; mkdir "$YL/BOS-1"
kontrol "sahte yedekte Info.plist yok" "[ ! -e '$YL/ARACLA-1/Info.plist' ] && [ -e '$YL/FINDER-1/Info.plist' ]"
"$BIN" --test yedekliste "$YL" | sort | sed 's/^/    /'
kontrol "Info.plist'siz yedek ad, sürüm ve tarihiyle listede" "'$BIN' --test yedekliste '$YL' | grep -q \"^ARACLA-1|Feridun.un iPhone.u|26.2|false|true|true\""
kontrol "Finder yedeği de listede, yarım kalan tamam sayılmıyor, boş klasör yok" "'$BIN' --test yedekliste '$YL' | grep -q '^FINDER-1|.*|true|true' && '$BIN' --test yedekliste '$YL' | grep -q '^YARIM-1|.*|false|true' && ! '$BIN' --test yedekliste '$YL' | grep -q BOS-1"

if [ "${1:-}" != yedek ]; then
echo "--- Telefon paneli"
baslat CEBIM_DEMO="$ORN" CEBIM_TEST="bolum:telefon;bekle:1.5;koyu:1;bekle:2.5;koyu:0;bolum:foto;bekle:1;bolum:telefon;cik"
bekle "adim-bitti:bolum:telefon" 200 && sleep 0.3 && cek "panel"
bekle "adim-bitti:koyu:1" && sleep 2.2 && cek "panel-koyu"
bekle "adim-bitti:bolum:foto" && cek "panel-fotograflar"
kontrol "panel açıldı ve kapandı" "bitir"
sed 's/^/    /' "$LOG" | grep -E 'panel|bolum'
kontrol "panelde telefon bilgileri" "grep -q 'panel:ad=Feridun.un iPhone.u bos=69000000000 foto=' '$LOG'"
Y=$(grep -m1 'panel-yerlesim:' "$LOG" | sed 's/.*panel-yerlesim://'); echo "  yerleşim: $Y"
ortada() { python3 -c "import sys,re; d=dict(re.findall(r'(\w+)=([-\d.]+)', sys.argv[1])); d={k:float(v) for k,v in d.items()}; sys.exit(0 if abs(d['sol']-d['sag'])<=1.5 and abs(d['yuzdeSol']-d['yuzdeSag'])<=1.5 and d['ust']>=30 and d['alt']>=20 else 1)" "$Y"; }
kontrol "panel yatayda ortalı, yüzde yazısı telefonun ortasında, kesilme yok" "ortada"
baslat CEBIM_DEMO="$ORN" CEBIM_DEMO_BILGI=yok CEBIM_TEST="bolum:telefon;bekle:1;cik"
bekle "adim-bitti:bolum:telefon" 200 && sleep 0.3 && cek "panel-bilgi-yok"
kontrol "bilgi okunamayınca da panel açılır" "bitir"

echo "--- Sıvı: açılışta boştan dolar (three.js)"
baslat CEBIM_DEMO="$ORN" CEBIM_HAREKET=1 CEBIM_TEST="seviye;bekle:0.6;seviye;bekle:3;seviye;bekle:0.5;cik"
bekle "adim:seviye" 200 && sleep 0.15 && cek "dolum-1"
bekle "adim-bitti:bekle:0.6" && cek "dolum-2"
bekle "adim-bitti:bekle:3" && sleep 0.2 && cek "dolum-3"
kontrol "sıvı testi kapandı" "bitir"
grep -E 'sivi:|seviye:' "$LOG" | sed 's/^/    /'
if grep -q 'sivi:webgl' "$LOG"; then
  S=$(grep 'seviye:' "$LOG" | sed 's/.*seviye://' | tr '\n' ' '); echo "  seviyeler: $S"
  kontrol "sıvı önce düşük, sonra gerçek seviyeye (%73) çıkıyor" "python3 -c \"import sys; a=[float(x) for x in sys.argv[1:]]; sys.exit(0 if len(a)==3 and a[0] < a[2]*0.95 and a[0] <= a[1] <= a[2] and abs(a[2]-0.73) < 0.02 else 1)\" $S"
else
  echo "UYARI: bu Mac'te WebGL açılamadı, three.js sıvısı denenemedi (eski sıvı çizildi)"
fi

echo "--- Pil sayfası ve her gelişte yeniden dolum"
baslat CEBIM_DEMO="$ORN" CEBIM_HAREKET=1 CEBIM_TEST="bekle:3;git:pil;seviye:pil;bekle:3;seviye:pil;koyu:1;bekle:2;koyu:0;git:telefon;seviye;bekle:3;seviye;git:foto;bekle:0.5;git:telefon;seviye;bekle:0.5;cik"
bekle "adim-bitti:seviye:pil" 300 && sleep 0.2 && cek "pil-dolum"
bekle "adim-bitti:bekle:3" && bekle "adim-bitti:seviye:pil" && cek "pil"
bekle "adim-bitti:koyu:1" && cek "pil-koyu"
bekle "adim-bitti:git:telefon" 300 && sleep 0.4 && cek "telefon-yeniden-dolum"
bekle "adim:cik" 300
kontrol "pil sayfası açıldı ve kapandı" "bitir"
grep -E 'pil-|seviye' "$LOG" | sed 's/^/    /'
Y=$(grep -m1 'pil-yerlesim:' "$LOG" | sed 's/.*pil-yerlesim://'); echo "  pil yerleşim: $Y"
kontrol "pil sayfası ortalı, yüzde pilin ortasında, kesilme yok" "ortala '$Y'"
if grep -q 'sivi:webgl' "$LOG"; then
  P=$(grep 'seviye:pil=' "$LOG" | sed 's/.*=//' | tr '\n' ' '); T=$(grep -E 'seviye:[0-9]' "$LOG" | sed 's/.*seviye://' | tr '\n' ' ')
  echo "  pil seviyeleri: $P  telefon seviyeleri: $T"
  kontrol "pil sıvısı gelince boştan doluyor (%89)" "python3 -c \"import sys; a=[float(x) for x in sys.argv[1:]]; sys.exit(0 if len(a)==2 and a[0] < 0.8 and abs(a[1]-0.89) < 0.02 else 1)\" $P"
  kontrol "telefona her dönüşte sıvı yeniden doluyor" "python3 -c \"import sys; a=[float(x) for x in sys.argv[1:]]; sys.exit(0 if len(a)==3 and a[0] < 0.6 and abs(a[1]-0.73) < 0.02 and a[2] < 0.6 else 1)\" $T"
fi

echo "--- Yer aç"
YTEL=$(mktemp -d)/tel; cp -Rp "$ORN" "$YTEL"
baslat CEBIM_DEMO="$YTEL" CEBIM_TEST="bolum:yer;bekle:1;yer:kopya;bekle:1;yer:benzer;bekle:1;yer:bulanik;bekle:1;yer:kopya;bekle:0.5;sil;bekle:1;cik"
bekle "adim-bitti:bolum:yer" 300 && sleep 0.3 && cek "yer-videolar"
bekle "adim-bitti:yer:kopya" && cek "yer-kopyalar"
bekle "adim-bitti:yer:benzer" && cek "yer-benzerler"
bekle "adim-bitti:yer:bulanik" && cek "yer-bulanik"
bekle "soru:" 200 && sleep 0.6 && cek "yer-sil-onay"
bekle "adim-bitti:sil" 200 && sleep 0.4 && cek "yer-bosaldi"
kontrol "yer aç açıldı ve kapandı" "bitir"
grep -E 'yer-|silindi|soru:' "$LOG" | sed 's/^/    /'
kontrol "kopya: IMG_1001 ile JPG kopyası tek grup" "grep -Eq 'kopya=(IMG_1001.HEIC\+IMG_1020.JPG|IMG_1020.JPG\+IMG_1001.HEIC) benzer=' '$LOG'"
kontrol "benzer: 2 saniye arayla çekilen iki kare, net olan başta" "grep -q 'benzer=IMG_1021.HEIC+IMG_1022.HEIC bulanik=' '$LOG'"
kontrol "bulanık: bulanık kare var, net kareler yok" "grep 'yer-bitti:' '$LOG' | grep -q 'bulanik=[^ ]*IMG_1023.JPG' && ! grep 'yer-bitti:' '$LOG' | grep -Eq 'bulanik=[^ ]*(IMG_1021|IMG_1024)'"
kontrol "videolar büyükten küçüğe" "grep -q 'video=IMG_1025.MOV,IMG_1016.MOV' '$LOG'"
kontrol "kopyalarda fazla olan seçili, saklanacak seçili değil" "grep -q 'yer-secili:1' '$LOG'"
kontrol "silmeden önce bir kez soruyor, yalnız fazla kopya silindi" "grep -q 'soru:1 öğe telefondan silinsin mi' '$LOG' && grep -q 'silindi:1' '$LOG' && { [ -e '$YTEL/IMG_1001.HEIC' ] || [ -e '$YTEL/IMG_1020.JPG' ]; } && ! { [ -e '$YTEL/IMG_1001.HEIC' ] && [ -e '$YTEL/IMG_1020.JPG' ]; }"

fi

echo "--- Yedek ve Dışa Aktar sayfaları (sahte yedekleme aracıyla)"
YK2=$(mktemp -d)/Backup; mkdir -p "$YK2"; IZ=$(mktemp); AK2=$(mktemp -d)
KIM=00008130-000A1B2C3D4E5F60
baslat CEBIM_DEMO="$ORN" CEBIM_YEDEK_KLASOR="$YK2" CEBIM_TEST_BOS=900000000000 CEBIM_YEDEK_ARACI="$PWD/araclar/sahte_yedek.sh" CEBIM_BIN="$BIN" CEBIM_SAHTE_IZ="$IZ" \
  CEBIM_AKTAR_KLASOR="$AK2" CEBIM_TEST_SIFRE=deneme123 CEBIM_TEST="bolum:yedek;bekle:0.5;yedekle;bekle:1;bolum:disaaktar;bekle:0.5;disaaktar:rehber;disaaktar:whatsapp;bolum:yedek;sifre;bekle:0.5;yedekle;bekle:1;bolum:disaaktar;bekle:0.5;disaaktar:arama;bekle:0.5;cik"
bekle "adim-bitti:bolum:yedek" 300 && cek "yedek-bos"
bekle "yedek-basladi" && sleep 1.5 && cek "yedek-suruyor"
bekle "bilgi:Yedek tamamlandı" 300 && sleep 0.5 && cek "yedek-bitti-onay"
bekle "adim-bitti:bolum:disaaktar" 300 && cek "disa-aktar"
bekle "aktar-bitti:whatsapp" 300 && sleep 0.4 && cek "disa-aktar-bitti"
bekle "soru:Yedeğe şifre koy" 300 && sleep 0.5 && cek "sifre-koy"
bekle "sifre-bitti" 300 && bekle "adim-bitti:yedekle" 300
bekle "adim-bitti:bolum:disaaktar" 300 && sleep 0.3 && cek "disa-aktar-sifreli"
bekle "adim:cik" 400
kontrol "yedek sayfaları açıldı ve kapandı" "bitir"
grep -E 'yedek-|aktar-|sifre-|soru:|bilgi:' "$LOG" | sed 's/^/    /'; echo "  araç: $(tr '\n' ' ' < "$IZ")"
kontrol "düğmeyle yedek alındı ve listede" "grep -q 'yedek $KIM' '$IZ' && grep -q 'yedek-durum:erisim=true yedek=$KIM sifreli=false' '$LOG'"
kontrol "yedekten rehber ve WhatsApp aktarıldı" "grep -q 'aktar-bitti:rehber:3 kişi' '$LOG' && grep -q 'aktar-bitti:whatsapp:2 sohbet' '$LOG' && ls -R '$AK2' | grep -q Rehber.vcf"
kontrol "şifre koyuldu, şifreli yedek alındı, arama geçmişi aktarıldı" "grep -q 'sifre-kondu $KIM' '$IZ' && grep -q 'sifreli=true' '$LOG' && grep -q 'aktar-bitti:arama:3 arama' '$LOG'"
kontrol "şifre günlüğe yazılmadı" "! grep -q deneme123 '$LOG'"
Y=$(grep -m1 'yedek-yerlesim:' "$LOG" | sed 's/.*yedek-yerlesim://'); echo "  yedek yerleşim: $Y"
kontrol "yedek sayfası ortalı" "ortala '$Y'"
Y=$(grep -m1 'disaaktar-yerlesim:' "$LOG" | sed 's/.*disaaktar-yerlesim://'); echo "  dışa aktar yerleşim: $Y"
kontrol "dışa aktar sayfası ortalı" "ortala '$Y'"

echo "--- Daha önce alınmış yedek (Info.plist yok), yarım yedek"
YK3=$(mktemp -d)/Backup; mkdir -p "$YK3"; AK3=$(mktemp -d); "$BIN" --test yedekyap "$YK3" $KIM >/dev/null
baslat CEBIM_DEMO="$ORN" CEBIM_YEDEK_KLASOR="$YK3" CEBIM_YEDEK_ARACI="$PWD/araclar/sahte_yedek.sh" CEBIM_AKTAR_KLASOR="$AK3" \
  CEBIM_TEST="bolum:yedek;bekle:0.5;bolum:disaaktar;disaaktar:rehber;cik"
bekle "adim-bitti:bolum:yedek" 300 && sleep 0.3 && cek "yedek-var"
kontrol "eski yedek denemesi kapandı" "bitir"
grep -E 'yedek-|aktar-' "$LOG" | sed 's/^/    /'
kontrol "eski yedek yeniden almadan görünüyor ve dışa aktarılıyor" "grep -q 'yedek=$KIM sifreli=false yarim=false' '$LOG' && grep -q 'aktar-bitti:rehber:3 kişi' '$LOG' && ls -R '$AK3' | grep -q Rehber.vcf"
CEBIM_SAHTE_DURUM=uploading "$BIN" --test yedekyap "$YK3" $KIM >/dev/null
baslat CEBIM_DEMO="$ORN" CEBIM_YEDEK_KLASOR="$YK3" CEBIM_YEDEK_ARACI="$PWD/araclar/sahte_yedek.sh" CEBIM_TEST="bolum:yedek;cik"
bekle "adim-bitti:bolum:yedek" 300 && cek "yedek-yarim"
bitir; kontrol "yarım yedek iyi sayılmıyor" "grep -q 'yedek=- sifreli=false yarim=true' '$LOG'"

chmod 000 "$YK3"
baslat CEBIM_DEMO="$ORN" CEBIM_YEDEK_KLASOR="$YK3" CEBIM_YEDEK_ARACI="$PWD/araclar/sahte_yedek.sh" CEBIM_TEST="pencere:940x620;bolum:yedek;koyu:1;cik"
bekle "adim-bitti:koyu:1" 300 && cek "yedek-izin-yok"
bitir; chmod 755 "$YK3"
Y=$(grep -m1 'yedek-yerlesim:' "$LOG" | sed 's/.*yedek-yerlesim://'); echo "  en küçük pencere, izin uyarısıyla: $Y"
kontrol "izin yokken söylüyor, en küçük pencereye sığıyor" "grep -q 'yedek-durum:erisim=false' '$LOG' && ortala '$Y'"

echo "--- Seçerek yedekleme"
YK4=$(mktemp -d)/Backup; mkdir -p "$YK4"; MS=$(mktemp -d)/Masaustu; mkdir -p "$MS"; IZ=$(mktemp); STEL=$(mktemp -d)/tel; cp -Rp "$ORN" "$STEL"
baslat CEBIM_DEMO="$STEL" CEBIM_YEDEK_KLASOR="$YK4" CEBIM_YEDEK_ARACI="$PWD/araclar/sahte_yedek.sh" CEBIM_BIN="$BIN" CEBIM_SAHTE_IZ="$IZ" CEBIM_MASAUSTU="$MS" \
  CEBIM_TEST_BOS=900000000000 CEBIM_TEST_SIFRE=deneme123 \
  CEBIM_TEST="bolum:yedek;bekle:0.3;tikla:satir-videolar;tikla:satir-arama;bekle:0.3;secerek;secim:hicbiri;secim:hepsi;bekle:0.5;koyu:1;bekle:0.5;koyu:0;secerek;sifre;bekle:0.5;secim:rehber,arama;bekle:0.5;secerek;cik"
bekle "adim-bitti:tikla:satir-arama" 300 && cek "sec-video"
bekle "secerek-bitti" 300; ls -R "$MS" | sed 's/^/    /'
kontrol "satıra tıklayınca işaretleniyor, arama geçmişi şifresizken seçilemiyor" "[ \$(grep -c 'tik:satir secili=videolar$' '$LOG') = 2 ]"
kontrol "yalnız video: tam yedek almadan Masaüstü'nde" "[ ! -s '$IZ' ] && [ \$(find '$MS' -type f | wc -l) = \$(ls '$ORN' | grep -c MOV) ] && cmp -s '$ORN/IMG_1016.MOV' \"\$(find '$MS' -name IMG_1016.MOV)\""
bekle "adim-bitti:secim:hepsi" 300 && cek "sec-hepsi"
bekle "adim-bitti:koyu:1" 300 && cek "sec-hepsi-koyu"
bekle "yedek-basladi" 300 && sleep 1.5 && cek "sec-suruyor"
bekle "bilgi:Yedek hazır.*" 100
bekle "adim:sifre" 600 ; bekle "adim-bitti:sifre" 300 && bekle "adim-bitti:secim:rehber,arama" 300 && cek "sec-sifreli"
bekle "adim:cik" 900
kontrol "seçerek yedekleme kapandı" "bitir"
grep -E 'yedek-|secerek-|secim:|yer:|soru:|bilgi:|tik:' "$LOG" | sed 's/^/    /'; ls -R "$MS" | sed 's/^/    /'
kontrol "hepsi: fotoğraf, video, WhatsApp, Mesajlar, Rehber, sesli not tek klasörde" "find '$MS' -path '*Foto*raflar/IMG_1001.jpg' | grep -q . && find '$MS' -name index.html | grep -q WhatsApp && find '$MS' -name index.html | grep -q Mesajlar && find '$MS' -name Rehber.vcf | grep -q . && find '$MS' -name '*toplant*.m4a' | grep -q . && [ \$(find '$MS' -path '*Foto*raflar/*' -type f | wc -l) = \$(ls '$ORN' | grep -vc MOV) ]"
kontrol "şifreli: arama geçmişi ve rehber" "grep -q 'secim:rehber,arama$' '$LOG' && find '$MS' -name 'Arama ge*.xlsx' | grep -q . && [ \$(find '$MS' -name Rehber.vcf | wc -l) = 2 ]"
kontrol "hiçbirinde eksik kalmadı, telefondan bir şey silinmedi" "[ \$(grep -c 'secerek-bitti:.*olmadi=$' '$LOG') = 3 ] && [ \$(ls '$STEL' | wc -l) = \$(ls '$ORN' | wc -l) ]"
kontrol "şifre günlüğe yazılmadı" "! grep -q deneme123 '$LOG'"
# Mac'te yer az, telefonda olmayan uygulama
baslat CEBIM_DEMO="$ORN" CEBIM_YEDEK_KLASOR="$YK4" CEBIM_YEDEK_ARACI="$PWD/araclar/sahte_yedek.sh" CEBIM_BIN="$BIN" CEBIM_SAHTE_IZ="$IZ" CEBIM_MASAUSTU="$MS" \
  CEBIM_TEST_BOS=1000000000 CEBIM_SAHTE_BOSA=1 CEBIM_TEST_SIFRE=yanlis CEBIM_TEST="bolum:yedek;yedekle;cik"
bekle "soru:Mac'te yer yetmeyebilir" 300 && sleep 0.7 && cek "yer-yetmez"
bekle "adim:cik" 300; bitir
kontrol "Mac'te yer yetmeyecekse önce söylüyor" "grep -q \"soru:Mac'te yer yetmeyebilir\" '$LOG'"
kontrol "araç yeni yedek almadıysa tamamlandı demiyor" "grep -q 'bilgi:Yedek tamamlanamadı' '$LOG'"

[ "${1:-}" = yedek ] && exit $HATA

echo "--- Bağlantı ekranları"
for d in araniyor kilitli okunuyor; do
  baslat CEBIM_DEMO="$ORN" CEBIM_DEMO_DURUM=$d CEBIM_TEST="bekle:1.5;cik"
  bekle "adim:bekle" 100 && sleep 0.5 && cek "durum-$d"
  kontrol "$d ekranı açıldı ve kapandı" "bitir"
done

echo "--- Gerçek telefon modu (bağlı telefon yok)"
LOG=$(mktemp); "$BIN" >/dev/null 2>&1 & PID=$!
sleep 4; cek "gercek-ilk-acilis"
kontrol "gerçek modda çökmeden açık kalır" "kill -0 $PID"
kill $PID 2>/dev/null; sleep 0.5

echo "--- Liste, seçim, ekran fotoğrafları, silme, Mac'e alma"
TEL=$(mktemp -d)/tel; cp -Rp "$ORN" "$TEL"
AL=$(mktemp -d)/Cebim
ADIMLAR="bolum:foto;bekle:1;sec:3;bekle:1.5;koyu:1;bekle:1.5;koyu:0;gorunum:ss;bekle:1.5;sec:hepsi;bekle:1;sil;gorunum:tumu;bekle:1;silkutusu:1;hedef:$AL;sec:4;aktar;bekle:1;cik"
baslat CEBIM_DEMO="$TEL" CEBIM_DEMO_ICLOUD=1 CEBIM_DEMO_YAVAS=1 CEBIM_TEST="$ADIMLAR"
bekle "adim:bekle:1" 120 && sleep 0.6 && cek "liste"
bekle "adim-bitti:sec:3" && cek "secili"
bekle "adim-bitti:koyu:1" && sleep 0.5 && cek "koyu"
bekle "adim-bitti:gorunum:ss" 200 && cek "ekran-fotograflari"
bekle "soru:" && sleep 0.6 && cek "sil-onay"
bekle "bilgi:" && sleep 0.6 && cek "silindi"
bekle "adim:aktar" && bekle "soru:.*Mac'e" && sleep 0.6 && cek "al-onay"
sleep 2.4; cek "aliniyor"
bekle "aktar-sonuc" 300 && sleep 0.6 && cek "alindi"
kontrol "uygulama kapandı" "bitir"
echo "  log:"; sed 's/^/    /' "$LOG"
kontrol "ekran fotoğrafları doğru bulundu" "grep -q 'ss-bitti:IMG_1011.PNG,IMG_1012.PNG,IMG_1013.HEIC,IMG_1014.PNG' '$LOG'"
kontrol "4 ekran fotoğrafı telefondan silindi" "grep -q 'silindi:4' '$LOG' && [ ! -e '$TEL/IMG_1011.PNG' ] && [ ! -e '$TEL/IMG_1014.PNG' ] && [ -e '$TEL/IMG_1001.HEIC' ]"
ls -la "$AL" 2>/dev/null
kontrol "4 öğe alındı ve telefondan silindi" "grep -q 'aktar-sonuc:alinan=4 silinen=4 hata=0' '$LOG'"
kontrol "alınanlar: video aynı, fotoğraflar JPG" "[ -f '$AL/IMG_1016.MOV' ] && [ -f '$AL/IMG_1015.jpg' ] && [ -f '$AL/IMG_1010.jpg' ] && [ -f '$AL/IMG_1009.JPG' ]"
kontrol "alınanlar telefondan silindi, diğerleri duruyor" "[ ! -e '$TEL/IMG_1016.MOV' ] && [ ! -e '$TEL/IMG_1010.HEIC' ] && [ -e '$TEL/IMG_1008.HEIC' ]"

echo "--- Net önizleme ve büyüt/küçült çubuğu"
baslat CEBIM_DEMO="$ORN" CEBIM_TEST="bolum:foto;bekle:2;boyut:150;boyut:340;boyut:90;bekle:0.5;boyut:150;cik"
bekle "adim-bitti:boyut:150" 300 && cek "izgara-normal"
bekle "adim-bitti:boyut:340" 300 && cek "izgara-buyuk"
bekle "adim-bitti:boyut:90" 300 && cek "izgara-kucuk"
kontrol "uygulama kapandı" "bitir"
grep -E 'onizleme' "$LOG" | sed 's/^/    /'
oniz() { python3 -c "
import sys,re
L=[dict((k,int(v)) for k,v in re.findall(r'(\w+)=(\d+)',l)) for l in open(sys.argv[1]) if l.startswith('onizleme:')]
if len(L)<4: sys.exit(1)
n,b,k=L[0],L[1],L[2]
ok=all(x['gorunen']>0 and x['net']==x['gorunen'] for x in L)
ok=ok and b['boy']>n['boy']>k['boy'] and b['istenen']>n['istenen'] and b['gorunen']<n['gorunen']<=k['gorunen']
sys.exit(0 if ok else 1)" "$LOG"; }
kontrol "çubukla hücreler büyüyüp küçülüyor, görünen her önizleme hücre boyunda net" "oniz"

echo "--- Hakkında penceresi"
baslat CEBIM_DEMO="$ORN" CEBIM_DEMO_DURUM=araniyor CEBIM_TEST="bekle:4;cik"
bekle "adim:bekle" 100
osascript -e 'tell application "System Events" to tell (first process whose unix id is '"$PID"') to click menu item "Cebim Hakkında" of menu 1 of menu bar item 2 of menu bar 1' 2>&1 || true
sleep 1; cek "hakkinda"
bitir
exit $HATA
