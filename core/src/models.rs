//! Frozen V13-D neural nets. Weights are little-endian arrays, with no ML runtime.
//! Spatial planner receives seven measurements plus seven zero semantic inputs.
use image::{
    GrayImage, RgbImage,
    imageops::{FilterType, resize},
};
use std::sync::LazyLock;
fn weights(data: &[u8]) -> Vec<f32> {
    data.chunks_exact(4)
        .map(|p| f32::from_le_bytes(p.try_into().unwrap()))
        .collect()
}
static PLANNER: LazyLock<Vec<f32>> =
    LazyLock::new(|| weights(include_bytes!("../resources/planner.f32")));
static READER: LazyLock<Vec<f32>> =
    LazyLock::new(|| weights(include_bytes!("../resources/reader.f32")));

fn standard<const N: usize>(x: &mut [f32; N], weights: &[f32]) {
    for i in 0..N {
        x[i] = ((x[i] - weights[i]) / weights[N + i]).clamp(-6., 6.)
    }
}
fn layer<const N: usize>(x: &[f32], w: &[f32], act: bool) -> [f32; N] {
    let mut out = [0.; N];
    for (&v, row) in x.iter().zip(w.chunks_exact(N)) {
        for j in 0..N {
            out[j] += row[j] * v
        }
    }
    for j in 0..N {
        out[j] += w[N * x.len() + j];
        if act {
            out[j] = out[j].tanh()
        }
    }
    out
}
pub fn bit(phase: f32, offset: f32, step: f32, log_n: f32, sd: f32) -> u8 {
    let mut x = [
        phase,
        phase.abs(),
        phase * phase,
        offset,
        offset.abs(),
        step * 0.2,
        log_n,
        sd,
    ];
    let w = &*READER;
    standard(&mut x, w);
    let a = layer::<48>(&x, &w[16..], true);
    let b = layer::<32>(&a, &w[448..], true);
    (layer::<1>(&b, &w[2016..], false)[0] > 0.) as u8
}
fn coarse(gray: &GrayImage) -> Vec<f32> {
    let small = resize(gray, 256, 256, FilterType::Triangle);
    let mut h = vec![[0f32; 32]; 4096];
    let w = &*PLANNER;
    for (i, p) in h.iter_mut().enumerate() {
        let mut f = [0f32; 14];
        for dy in 0..4 {
            for dx in 0..4 {
                let u = (i % 64 * 4 + dx) as i32;
                let v = (i / 64 * 4 + dy) as i32;
                let at = |x: i32, y: i32| {
                    small.get_pixel((u + x).clamp(0, 255) as u32, (v + y).clamp(0, 255) as u32)[0]
                        as f32
                };
                let t = at(0, 0);
                let d = [
                    at(-1, 0) - 2. * t + at(1, 0),
                    at(0, -1) - 2. * t + at(0, 1),
                    at(1, 1) - at(-1, -1),
                    at(-1, 1) - at(1, -1),
                ];
                f[0] += t / 255.;
                f[1] += (t / 255.).powi(2);
                for j in 0..4 {
                    f[2 + j] += d[j].abs().ln_1p()
                }
                if !(6.375..=248.625).contains(&t) {
                    f[6] += 1.
                }
            }
        }
        for x in &mut f {
            *x /= 16.
        }
        standard(&mut f, w);
        *p = layer::<32>(&f, &w[28..], true);
    }
    let mut out = vec![0.; 4096];
    for (i, value) in out.iter_mut().enumerate() {
        let mut patch = [0f32; 288];
        for k in 0..9 {
            let y = (i / 64 + k / 3).clamp(1, 64) - 1;
            let x = (i % 64 + k % 3).clamp(1, 64) - 1;
            patch[k * 32..k * 32 + 32].copy_from_slice(&h[y * 64 + x])
        }
        let conv = layer::<24>(&patch, &w[508..], true);
        let y = layer::<2>(&conv, &w[7444..], false);
        *value = (0.18 + y[0].clamp(0.02, 3.8).powf(1.1)) * (0.5 + y[1].clamp(0.2, 1.));
    }
    let mean = out.iter().sum::<f32>() / 4096.;
    for f in &mut out {
        *f = (*f / mean).clamp(0.16, 2.4)
    }
    out
}
fn lerp(t: &[f32], x: usize, y: usize, w: usize, h: usize) -> f32 {
    let u = ((x as f32 + 0.5) * 64. / w as f32 - 0.5).clamp(0., 63.);
    let v = ((y as f32 + 0.5) * 64. / h as f32 - 0.5).clamp(0., 63.);
    let (a, b) = (u as usize, v as usize);
    let row = |i: usize| t[i * 64 + a] * (1. - u.fract()) + t[i * 64 + (a + 1).min(63)] * u.fract();
    row(b) * (1. - v.fract()) + row((b + 1).min(63)) * v.fract()
}
pub fn plan(rgb: &RgbImage, gray: &GrayImage) -> (Vec<f32>, Vec<i16>) {
    let (w, h) = (rgb.width() as usize, rgb.height() as usize);
    let field = coarse(gray);
    let mut score = vec![0f32; w * h];
    let mut span = vec![0u8; w * h];
    let a = rgb.as_raw();
    let g = gray.as_raw();
    let mut border = [0usize; 256];
    for i in 0..w * h {
        let (x, y) = (i % w, i / w);
        if x == 0 || x + 1 == w || y == 0 || y + 1 == h {
            border[g[i] as usize] += 1
        }
        let mut hi = 0u8;
        let mut lo = 255u8;
        let mut sum = [0i32; 3];
        let mut count = 0;
        for v in y.saturating_sub(2)..=(y + 2).min(h - 1) {
            for u in x.saturating_sub(2)..=(x + 2).min(w - 1) {
                let j = v * w + u;
                hi = hi.max(g[j]);
                lo = lo.min(g[j]);
                for c in 0..3 {
                    sum[c] += a[j * 3 + c] as i32
                }
                count += 1;
            }
        }
        span[i] = hi - lo;
        let rgb = &a[3 * i..3 * i + 3];
        let chroma = rgb.iter().max().unwrap() - rgb.iter().min().unwrap();
        let local = (0..3)
            .map(|c| ((sum[c] + count / 2) / count - rgb[c] as i32).abs())
            .sum::<i32>() as f32
            / 3.;
        score[i] = (local.min(60.) * span[i].min(140) as f32).sqrt()
            * (0.25 + chroma.min(100) as f32 / 100.);
    }
    let mut sorted = score.clone();
    let q = (*sorted
        .select_nth_unstable_by(w * h * 89 / 100, f32::total_cmp)
        .1)
        .max(1.);
    drop(sorted);
    let mut caps = vec![7i16; w * h];
    for (i, x) in score.iter_mut().enumerate() {
        if span[i] == 0 {
            *x = if border[g[i] as usize] as f32 > 0.42 * ((w + h) * 2) as f32 {
                -1.
            } else {
                0.
            };
        } else if *x >= q {
            *x = 1. + (*x / 50.).min(1.);
            caps[i] = 16;
        } else {
            let f = lerp(&field, i % w, i / w, w, h);
            *x = 0.045
                * (0.3 + 0.7 * f).clamp(0.26, 1.9)
                * (0.035 + (((span[i] as f32).ln_1p() - 0.55) / 2.7).clamp(0., 1.4));
        }
    }
    (score, caps)
}
