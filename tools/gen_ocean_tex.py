# Textures de mer (16 déc.) : normal maps de vagues (spectre de Phillips, FFT, périodiques) et
# écume à bulles (Worley 3 échelles). Lancer depuis la racine du projet : python3 tools/gen_ocean_tex.py
import numpy as np
from PIL import Image
rng = np.random.default_rng(7)

def phillips_height(N, L, wind_ms, wind_dir=(1.0, 0.0), kmin=0.0, kmax=1e9, seed=1, damp=0.0, cap=0.0):
    """Hauteur périodique NxN sur un carré de L m par spectre de Phillips (+ ondes capillaires)."""
    r = np.random.default_rng(seed)
    g = 9.81
    k = np.fft.fftfreq(N, d=L / N) * 2 * np.pi
    kx, ky = np.meshgrid(k, k)
    kk = np.sqrt(kx**2 + ky**2) + 1e-9
    Lw = wind_ms**2 / g
    wd = np.array(wind_dir) / np.linalg.norm(wind_dir)
    cosk = (kx * wd[0] + ky * wd[1]) / kk
    P = np.exp(-1.0 / (kk * Lw)**2) / kk**4 * np.abs(cosk)**2
    P *= (cosk > 0) * 1.0 + (cosk <= 0) * 0.3   # peu d'ondes contre le vent
    P *= np.exp(-(kk * damp)**2) if damp > 0 else 1.0
    P[(kk < kmin) | (kk > kmax)] = 0
    P[0, 0] = 0
    xi = (r.standard_normal((N, N)) + 1j * r.standard_normal((N, N))) / np.sqrt(2)
    h0 = xi * np.sqrt(P / 2)
    h = np.fft.ifft2(h0).real * N * N
    if cap > 0:
        # ondes capillaires / clapotis très fin, isotrope
        Pc = np.exp(-(kk * cap)**2) * (kk > kmax * 0.6)
        xi2 = (r.standard_normal((N, N)) + 1j * r.standard_normal((N, N))) / np.sqrt(2)
        h += np.fft.ifft2(xi2 * np.sqrt(Pc / 2)).real * N * N * 0.02
    return h

def normal_map(h, L, rms_target, choppy=0.0):
    N = h.shape[0]
    dx = L / N
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * dx)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * dx)
    if choppy > 0:
        # crêtes plus pincées : accentue les pentes du côté des crêtes (vagues de vent)
        hh = (h - h.min()) / (h.max() - h.min())
        w = 1.0 + choppy * hh**2
        gx *= w; gy *= w
    rms = np.sqrt((gx**2 + gy**2).mean() / 2)
    s = rms_target / rms
    gx *= s; gy *= s
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    img = ((n * 0.5 + 0.5) * 255).round().clip(0, 255).astype(np.uint8)
    return img, rms * s

N = 512
# micro_a : vagues de vent courtes (0,3 à 6 m) sur un carré de 24 m ; le shader lit en repère vent (u = vent)
def slope_rms(h, L):
    dx = L / h.shape[0]
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * dx); gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * dx)
    return np.sqrt((gx**2 + gy**2).mean() / 2)
def mixh(parts, L):
    # parts : (hauteur, poids de pente) ; chaque composante normalisée par sa pente rms
    return sum(h / slope_rms(h, L) * w for h, w in parts)
ha = phillips_height(N, 24.0, 7.0, kmin=2*np.pi/9.0, kmax=2*np.pi/0.6, seed=11)
ha2 = phillips_height(N, 24.0, 4.0, kmin=2*np.pi/2.5, kmax=2*np.pi/0.25, seed=12)
ia, r = normal_map(mixh([(ha, 1.0), (ha2, 0.45)], 24.0), 24.0, 0.2, choppy=1.2)
Image.fromarray(ia).save("assets/textures/ocean/wave_n_a.png")
# micro_b : rides fines (5 cm à 1,2 m) sur 6 m, plus isotropes
hb = phillips_height(N, 6.0, 3.5, wind_dir=(1.0, 0.35), kmin=2*np.pi/2.0, kmax=2*np.pi/0.2, seed=21)
hb2 = phillips_height(N, 6.0, 2.0, wind_dir=(1.0, -0.2), kmin=2*np.pi/0.5, kmax=2*np.pi/0.06, seed=22)
ib, r2 = normal_map(mixh([(hb, 1.0), (hb2, 0.5)], 6.0), 6.0, 0.36, choppy=0.6)
Image.fromarray(ib).save("assets/textures/ocean/wave_n_b.png")
print("normals rms", r, r2)

# écume à bulles : cellules de Worley à 3 échelles (parois claires, centres un peu plus sombres),
# trouées par un fbm (nappes), périodique
def worley(N, cells, seed):
    r = np.random.default_rng(seed)
    pts = r.random((cells, cells, 2))
    ys, xs = np.mgrid[0:N, 0:N] / N * cells
    f1 = np.full((N, N), 9.0); f2 = np.full((N, N), 9.0)
    ci = np.floor(xs).astype(int); cj = np.floor(ys).astype(int)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            ii = (ci + di) % cells; jj = (cj + dj) % cells
            px = pts[jj, ii, 0] + ci + di; py = pts[jj, ii, 1] + cj + dj
            d = np.sqrt((xs - px)**2 + (ys - py)**2)
            m = d < f1
            f2 = np.where(m, f1, np.minimum(f2, d)); f1 = np.where(m, d, f1)
    return f1, f2
def fbm(N, base, oct, seed):
    r = np.random.default_rng(seed); out = np.zeros((N, N)); amp = 1.0; f = base
    for o in range(oct):
        k = np.fft.fftfreq(N) * N
        kx, ky = np.meshgrid(k, k); kk = np.sqrt(kx**2 + ky**2) + 1e-9
        P = np.exp(-((kk - f) / (f * 0.5))**2)
        xi = r.standard_normal((N, N)) + 1j * r.standard_normal((N, N))
        out += amp * np.fft.ifft2(xi * P).real
        amp *= 0.5; f *= 2
    return (out - out.min()) / (out.max() - out.min())
foam = np.zeros((N, N))
for cells, w, sd in ((14, 0.45, 3), (28, 0.35, 4), (56, 0.2, 5)):
    f1, f2 = worley(N, cells, sd)
    wall = np.clip((f2 - f1) * cells * 0.9, 0, 1)      # 1 au centre de la bulle, 0 sur la paroi
    bub = 1.0 - 0.55 * wall**1.5                          # parois brillantes, centre un peu sombre
    foam += w * bub
patch = fbm(N, 3, 4, 9)
foam = foam * (0.78 + 0.32 * patch)
foam = (foam - foam.min()) / (foam.max() - foam.min())
Image.fromarray((foam * 255).astype(np.uint8), "L").save("assets/textures/ocean/foam_bubbles.png")
print("foam mean", foam.mean())
