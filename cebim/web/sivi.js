// Cebim: telefonun içindeki sıvı (three.js). Powered by Feridun Akgüngör
import {
  WebGLRenderer, Scene, OrthographicCamera, PlaneGeometry, ShaderMaterial, Mesh,
  BufferGeometry, Float32BufferAttribute, Points, Color, Vector3, DoubleSide,
} from 'three';

const DERINLIK = 0.42;      // kabın derinliği (genişlik 1)
const EGIM = 0.21;          // kamera aşağı bakış açısı (radyan)
const durum = {
  hedef: 0, seviye: 0, baslangic: 0, dolumBas: -1, dolumSure: 2.6,
  foto: 0, fotoHedef: 0, egim: 0, egimHiz: 0, genlik: 0.006, azalt: false, hazir: false,
};

function haber(m) {
  try { window.webkit.messageHandlers.cebim.postMessage(m); } catch (e) { /* tarayıcıda deneme */ }
}

let renderer;
try {
  renderer = new WebGLRenderer({ antialias: true, alpha: true, premultipliedAlpha: true, powerPreference: 'low-power' });
} catch (e) { haber({ olay: 'yok', neden: String(e) }); throw e; }
if (!renderer.getContext()) { haber({ olay: 'yok', neden: 'webgl' }); throw new Error('webgl yok'); }
renderer.setClearColor(0x000000, 0);
renderer.debug.onShaderError = (gl, program, vs, fs) => {
  const g = (sh) => (gl.getShaderInfoLog(sh) || '').slice(0, 300);
  haber({ olay: 'yok', neden: 'shader ' + g(vs) + ' ' + g(fs) + ' ' + (gl.getProgramInfoLog(program) || '').slice(0, 200) });
};
window.addEventListener('error', (e) => haber({ olay: 'yok', neden: 'js ' + e.message }));
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
document.body.appendChild(renderer.domElement);

const sahne = new Scene();
const kamera = new OrthographicCamera(-0.5, 0.5, 1, 0, -10, 10);
let H = 2; // kabın yüksekliği (genişliğe oranı), boyut() ayarlar

// Ortak dalga işlevi (GLSL). x: -0.5..0.5, z: -D/2..D/2
const DALGA = `
uniform float uZaman, uGenlik, uEgim, uSeviye, uDerinlik;
float dalga(float x, float z) {
  float t = uZaman;
  float h = sin(x * 9.0 + t * 1.55 + z * 2.0) * 0.55
          + sin(x * 17.0 - t * 2.25 + z * 7.0) * 0.28
          + sin((x * 0.6 + z) * 29.0 + t * 3.4) * 0.12
          + sin((x - z * 0.8) * 41.0 - t * 4.1) * 0.05;
  return uGenlik * h + uEgim * x;
}
`;

const ortak = () => ({
  uZaman: { value: 0 }, uGenlik: { value: durum.genlik }, uEgim: { value: 0 },
  uSeviye: { value: 0 }, uDerinlik: { value: DERINLIK }, uFoto: { value: 0 },
  uIsik: { value: new Vector3(-0.35, 0.9, 0.55).normalize() },
  uAcik: { value: new Color(0x5fe0c4) }, uOrta: { value: new Color(0x1ba88c) },
  uKoyu: { value: new Color(0x0b6e5a) }, uFotoRenk: { value: new Color(0x0a5a4b) },
});
const birlesik = ortak();

// --- Ön yüz: suyun gövdesi
const onGeo = new PlaneGeometry(1, 1, 128, 1);
onGeo.translate(0, 0.5, 0); // y: 0..1
const onMat = new ShaderMaterial({
  uniforms: birlesik, transparent: true, depthWrite: false, premultipliedAlpha: true,
  vertexShader: DALGA + `
    varying vec2 vUv; varying float vY; varying float vUst;
    void main() {
      float x = position.x;
      float ust = uSeviye + dalga(x, uDerinlik * 0.5);
      float y = mix(0.0, ust, position.y);
      vUv = vec2(x + 0.5, position.y); vY = y; vUst = ust;
      gl_Position = projectionMatrix * modelViewMatrix * vec4(x, y, uDerinlik * 0.5, 1.0);
    }`,
  fragmentShader: `
    uniform float uZaman, uSeviye, uFoto; uniform vec3 uAcik, uOrta, uKoyu, uFotoRenk;
    varying vec2 vUv; varying float vY; varying float vUst;
    float kostik(vec2 p, float t) {
      float c = 0.0;
      for (int i = 0; i < 3; i++) {
        float fi = float(i);
        vec2 q = p * (6.0 + fi * 3.5) + vec2(t * (0.35 + fi * 0.12), -t * (0.22 + fi * 0.09));
        c += abs(sin(q.x + sin(q.y * 1.3 + t))) * abs(sin(q.y * 1.1 + sin(q.x * 0.9 - t * 0.7)));
      }
      return pow(1.0 - c / 3.0, 6.0);
    }
    void main() {
      float derin = clamp((vUst - vY) / max(uSeviye, 0.001), 0.0, 1.0); // 0 yüzey, 1 dip
      vec3 renk = mix(uAcik, uOrta, smoothstep(0.0, 0.18, vUst - vY));
      renk = mix(renk, uKoyu, smoothstep(0.1, 1.0, derin) * 0.75);
      // Fotoğraf ve videoların payı: altta daha koyu, dalgalı sınırlı katman
      float sinir = uFoto * uSeviye + sin(vUv.x * 11.0 + uZaman * 0.9) * 0.008 + sin(vUv.x * 23.0 - uZaman * 1.3) * 0.004;
      float fk = (uFoto > 0.001) ? 1.0 - smoothstep(sinir - 0.012, sinir + 0.004, vY) : 0.0;
      renk = mix(renk, uFotoRenk, fk * 0.92);
      // Işık hareleri (kostik), yüzeye yakın güçlü
      float k = kostik(vec2(vUv.x, vY * 0.8), uZaman) * (1.0 - derin * 0.8);
      renk += vec3(0.55, 0.9, 0.8) * k * 0.22 * (1.0 - fk * 0.6);
      // Yukarıdan inen ışık hüzmeleri
      float huzme = pow(max(0.0, sin(vUv.x * 7.0 + 0.6 + sin(uZaman * 0.3) * 0.4)), 8.0) * (1.0 - derin);
      renk += vec3(0.6, 1.0, 0.9) * huzme * 0.06;
      // Kenarlarda camın kırdığı koyuluk
      float kenar = smoothstep(0.0, 0.09, vUv.x) * smoothstep(0.0, 0.09, 1.0 - vUv.x);
      renk *= mix(0.78, 1.0, kenar);
      // Yüzeyin hemen altındaki parlak menisküs çizgisi
      float men = smoothstep(0.012, 0.0, vUst - vY);
      renk = mix(renk, vec3(0.86, 1.0, 0.96), men * 0.55);
      float alfa = 0.96;
      gl_FragColor = vec4(renk * alfa, alfa);
    }`,
});
const onYuz = new Mesh(onGeo, onMat);
onYuz.renderOrder = 1;
sahne.add(onYuz);

// --- Üst yüz: dalgalanan yüzey
const ustGeo = new PlaneGeometry(1, DERINLIK, 128, 32);
ustGeo.rotateX(-Math.PI / 2);
const ustMat = new ShaderMaterial({
  uniforms: birlesik, transparent: true, depthWrite: false, side: DoubleSide, premultipliedAlpha: true,
  vertexShader: DALGA + `
    varying vec3 vN; varying vec2 vP;
    void main() {
      float x = position.x, z = position.z;
      float e = 0.004;
      float h = dalga(x, z);
      vec3 dx = vec3(2.0 * e, dalga(x + e, z) - dalga(x - e, z), 0.0);
      vec3 dz = vec3(0.0, dalga(x, z + e) - dalga(x, z - e), 2.0 * e);
      vN = normalize(cross(dz, dx));
      vP = vec2(x, z);
      gl_Position = projectionMatrix * modelViewMatrix * vec4(x, uSeviye + h, z, 1.0);
    }`,
  fragmentShader: `
    uniform vec3 uIsik, uAcik, uOrta; uniform float uZaman, uDerinlik;
    varying vec3 vN; varying vec2 vP;
    void main() {
      vec3 n = normalize(vN);
      vec3 g = normalize(vec3(0.0, 0.55, 1.0)); // bakış
      float fres = pow(1.0 - max(dot(n, g), 0.0), 3.0);
      vec3 yans = reflect(-uIsik, n);
      float par = pow(max(dot(yans, g), 0.0), 60.0);
      float par2 = pow(max(dot(yans, normalize(vec3(0.4, 0.7, 0.6))), 0.0), 24.0);
      float arka = smoothstep(uDerinlik * 0.5, -uDerinlik * 0.5, vP.y); // arkaya doğru açılır
      vec3 renk = mix(uOrta, uAcik, 0.55 + 0.45 * arka);
      renk = mix(renk, vec3(0.9, 1.0, 0.97), fres * 0.6);
      renk += vec3(1.0) * (par * 0.9 + par2 * 0.25);
      float alfa = 0.93;
      gl_FragColor = vec4(renk * alfa, alfa);
    }`,
});
const ustYuz = new Mesh(ustGeo, ustMat);
ustYuz.renderOrder = 2;
sahne.add(ustYuz);

// --- Kabarcıklar
const KABARCIK = 26;
const kGeo = new BufferGeometry();
const kTohum = new Float32Array(KABARCIK * 3);
for (let i = 0; i < KABARCIK; i++) { kTohum[i * 3] = Math.random() - 0.5; kTohum[i * 3 + 1] = Math.random(); kTohum[i * 3 + 2] = 0.5 + Math.random(); }
kGeo.setAttribute('position', new Float32BufferAttribute(new Float32Array(KABARCIK * 3), 3));
kGeo.setAttribute('tohum', new Float32BufferAttribute(kTohum, 3));
const kMat = new ShaderMaterial({
  uniforms: Object.assign(birlesik, { uOlcek: { value: 1 }, uGorunur: { value: 1 } }),
  transparent: true, depthWrite: false, premultipliedAlpha: true,
  vertexShader: DALGA + `
    attribute vec3 tohum; uniform float uOlcek; varying float vA;
    void main() {
      float hiz = 0.06 + tohum.z * 0.07;
      float ust = max(uSeviye - 0.015, 0.0);
      float y = mod(tohum.y * 7.0 + uZaman * hiz, 1.0) * ust;
      float x = tohum.x * 0.86 + sin(uZaman * (1.0 + tohum.z) + tohum.y * 20.0) * 0.012;
      vA = smoothstep(0.0, 0.08, y) * smoothstep(ust, ust - 0.06, y) * step(0.02, uSeviye);
      gl_PointSize = (2.0 + tohum.z * 3.5) * uOlcek;
      gl_Position = projectionMatrix * modelViewMatrix * vec4(x, y, uDerinlik * 0.5 + 0.001, 1.0);
    }`,
  fragmentShader: `
    uniform float uGorunur; varying float vA;
    void main() {
      vec2 p = gl_PointCoord - 0.5; float r = length(p);
      if (r > 0.5) discard;
      float halka = smoothstep(0.5, 0.36, r) - smoothstep(0.32, 0.12, r) * 0.6;
      float isik = smoothstep(0.18, 0.0, length(p - vec2(-0.14, -0.14)));
      float a = (halka * 0.55 + isik * 0.6) * vA * uGorunur;
      gl_FragColor = vec4(vec3(0.92, 1.0, 0.97) * a, a);
    }`,
});
const kabarcik = new Points(kGeo, kMat);
kabarcik.renderOrder = 3;
kabarcik.frustumCulled = false;
sahne.add(kabarcik);

function boyut() {
  const w = window.innerWidth || 1, h = window.innerHeight || 1;
  renderer.setSize(w, h, false);
  renderer.domElement.style.width = w + 'px';
  renderer.domElement.style.height = h + 'px';
  // Ortografik kamera, aşağı doğru hafif eğik: ön yüz genişliği tam kaplar, yüzey ince bir şerit olarak görünür.
  // Kamera uzayında y' = y·cos(a) − z·sin(a): ön alt kenar ekranın altına, dolu kabın arka üst kenarı ekranın üstüne oturur.
  const gorunenH = h / w;
  H = (gorunenH - DERINLIK * Math.sin(EGIM)) / Math.cos(EGIM);
  const alt = -(DERINLIK * 0.5) * Math.sin(EGIM);
  kamera.left = -0.5; kamera.right = 0.5;
  kamera.bottom = alt; kamera.top = alt + gorunenH;
  kamera.position.set(0, 0, 0);
  kamera.rotation.set(-EGIM, 0, 0);
  kamera.updateMatrixWorld();
  kamera.updateProjectionMatrix();
  birlesik.uOlcek.value = Math.min(window.devicePixelRatio || 1, 2) * (w / 186);
}
window.addEventListener('resize', boyut);
boyut();

const yumusak = (t) => 1 - Math.pow(1 - t, 3);
let onceki = performance.now() / 1000, zaman = 0;

function kare() {
  const simdi = performance.now() / 1000;
  const dt = Math.min(0.05, simdi - onceki); onceki = simdi;
  if (!durum.azalt) zaman += dt;
  // Seviye: dolum sırasında boştan hedefe yükselir
  let genlikHedef = 0.006;
  if (durum.dolumBas >= 0) {
    const p = Math.min(1, (simdi - durum.dolumBas) / durum.dolumSure);
    durum.seviye = durum.baslangic + (durum.hedef - durum.baslangic) * yumusak(p);
    genlikHedef = 0.006 + 0.02 * (1 - p);
    if (p >= 1) { durum.dolumBas = -1; durum.egimHiz += (durum.hedef > durum.baslangic ? -0.5 : 0.5); }
    else durum.egimHiz += Math.sin(simdi * 7.0) * 0.02;
  }
  // Çalkalanma: sönümlü yay
  const k = 38, c = 2.6;
  durum.egimHiz += (-k * durum.egim - c * durum.egimHiz) * dt;
  durum.egim += durum.egimHiz * dt;
  durum.genlik += (genlikHedef - durum.genlik) * Math.min(1, dt * 2.5);
  durum.foto += (durum.fotoHedef - durum.foto) * Math.min(1, dt * 1.8);
  const u = birlesik;
  u.uZaman.value = zaman;
  u.uSeviye.value = durum.seviye * H;
  u.uGenlik.value = durum.azalt ? 0 : durum.genlik;
  u.uEgim.value = durum.azalt ? 0 : Math.max(-0.12, Math.min(0.12, durum.egim * 0.12));
  u.uFoto.value = durum.foto;
  u.uGorunur.value = durum.azalt ? 0 : 1;
  onYuz.visible = ustYuz.visible = durum.seviye > 0.002;
  renderer.render(sahne, kamera);
  requestAnimationFrame(kare);
}

window.cebim = {
  /** doluluk ve fotoPay: 0..1. animasyon: boştan/eskiden yükselerek dolsun */
  ayarla(doluluk, fotoPay, animasyon) {
    const d = Math.max(0, Math.min(1, +doluluk || 0));
    durum.fotoHedef = Math.max(0, Math.min(1, +fotoPay || 0));
    if (animasyon && !durum.azalt && Math.abs(d - durum.seviye) > 0.001) {
      durum.baslangic = durum.seviye; durum.hedef = d; durum.dolumBas = performance.now() / 1000;
      durum.dolumSure = durum.baslangic === 0 ? 2.6 : 1.4;
      durum.egimHiz += 0.8;
    } else {
      durum.hedef = d; durum.seviye = d; durum.dolumBas = -1; durum.foto = durum.fotoHedef;
    }
    return 'tamam';
  },
  hareketAzalt(a) { durum.azalt = !!a; return 'tamam'; },
  /** Test için: şu anki seviye */
  seviye() { return durum.seviye; },
  /** Pencere sarsılınca hafif çalkalansın */
  sars(g) { if (!durum.azalt) durum.egimHiz += Math.max(-2, Math.min(2, +g || 0)); return 'tamam'; },
};
document.addEventListener('contextmenu', (e) => e.preventDefault());
requestAnimationFrame(kare);
haber({ olay: 'hazir', webgl: true });
