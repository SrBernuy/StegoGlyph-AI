//! Native port of the V13.1 Detail path. Integer geometry is part of the V14 format.
//! This stream is a reproducible layout, not a source of cryptographic randomness.
use crate::{
    INVALID, Result, models,
    packet::{PROFILES, Profile, profile},
};
use image::{GrayImage, RgbImage};
const LEVELS: [f32; 6] = [3., 3.6, 4.2, 5.6, 7.8, 11.];
const MASK: u32 = 0x7fff_ffff;
struct Stream(u64);
impl Stream {
    fn next(&mut self) -> u32 {
        self.0 = self
            .0
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (self.0 >> 32) as u32
    }
}
struct Noise {
    v: Vec<i32>,
    pitch: usize,
    cols: usize,
}
impl Noise {
    fn new(w: usize, h: usize, pitch: usize, r: &mut Stream) -> Self {
        let cols = w / pitch + 2;
        let v = (0..cols * (h / pitch + 2))
            .map(|_| (0..4).map(|_| (r.next() % 256) as i32).sum::<i32>() - 510)
            .collect();
        Self { v, pitch, cols }
    }
    fn at(&self, x: usize, y: usize) -> i32 {
        let p = self.pitch;
        let j = y / p * self.cols + x / p;
        let (u, v) = ((x % p) as i32, (y % p) as i32);
        let t = p as i32;
        let row = |i: usize| (t - u) * self.v[i] + u * self.v[i + 1];
        ((t - v) * row(j) + v * row(j + self.cols)) / (t * t)
    }
}
struct Layout {
    ids: Vec<u32>,
    groups: usize,
}
fn sign(key: u32) -> i64 {
    if key > MASK { 1 } else { -1 }
}
impl Layout {
    fn new(w: usize, h: usize) -> Self {
        let mut r = Stream(120723);
        let cols = w.div_ceil(4);
        let groups = cols * h.div_ceil(4);
        let mut rank: Vec<u32> = (0..groups as u32).collect();
        for j in (1..groups).rev() {
            rank.swap(j, r.next() as usize % (j + 1))
        }
        for id in &mut rank {
            *id |= r.next() & !MASK
        }
        let f = [11, 3, 11, 3].map(|p| Noise::new(w, h, p, &mut r));
        let mut ids = Vec::with_capacity(w * h);
        for y in 0..h {
            for x in 0..w {
                let shift =
                    |i: usize| (f[i].at(x, y) * 32 + f[i + 1].at(x, y) * 13).div_euclid(1480);
                let u = (x as i32 + shift(0)).clamp(0, w as i32 - 1) as usize;
                let v = (y as i32 + shift(2)).clamp(0, h as i32 - 1) as usize;
                ids.push(rank[(v / 4) * cols + u / 4])
            }
        }
        Self { ids, groups }
    }
}
fn luma(p: &[u8]) -> u8 {
    ((19595 * p[0] as u32 + 38470 * p[1] as u32 + 7471 * p[2] as u32 + 32768) >> 16) as u8
}
fn gray(im: &RgbImage) -> GrayImage {
    GrayImage::from_raw(
        im.width(),
        im.height(),
        im.as_raw().chunks_exact(3).map(luma).collect(),
    )
    .unwrap()
}
#[derive(Default, Copy, Clone)]
struct Sum {
    l: i64,
    s: i64,
    n: usize,
}
struct Signal {
    totals: Vec<Sum>,
    mean: f64,
}
impl Signal {
    fn new(layout: &Layout, pixels: &[u8]) -> Self {
        let mut totals = vec![Sum::default(); layout.groups];
        let mut m = 0i64;
        for (&k, &g) in layout.ids.iter().zip(pixels) {
            let bucket = &mut totals[(k & MASK) as usize];
            bucket.l += sign(k) * g as i64;
            bucket.s += sign(k);
            bucket.n += 1;
            m += g as i64;
        }
        Self {
            totals,
            mean: m as f64 / pixels.len() as f64,
        }
    }
    fn project(&self, n: usize) -> (Vec<f64>, Vec<f64>) {
        let mut sums = vec![Sum::default(); n];
        for (i, s) in self.totals.iter().enumerate() {
            let a = &mut sums[i % n];
            a.l += s.l;
            a.s += s.s;
            a.n += s.n
        }
        let norm: Vec<_> = sums
            .iter()
            .map(|s| 8. * (s.n.max(1) as f64).sqrt())
            .collect();
        let value = sums
            .iter()
            .zip(&norm)
            .map(|(s, d)| (s.l as f64 - self.mean * s.s as f64) / d)
            .collect();
        (value, norm)
    }
}
fn extract(p: Profile, values: &[f64], step: f32) -> Option<Vec<u8>> {
    let mut features = Vec::with_capacity(values.len());
    let mut mean = 0.;
    let mut sq = 0.;
    for &v in values {
        let x = v / step as f64;
        let off = x - x.round_ties_even();
        mean += off;
        sq += off * off;
        features.push((
            (x - 2. * (x / 2.).round_ties_even()) as f32,
            off as f32,
            x.round_ties_even() as i64 as u8 & 1,
        ))
    }
    let n = values.len() as f64;
    let sd = (sq / n - (mean / n).powi(2)).max(0.).sqrt() as f32;
    let log_n = (n.log2() / 10.) as f32;
    let mut hard = vec![0; values.len() / 8];
    let mut bytes = hard.clone();
    for (i, (phase, off, b)) in features.into_iter().enumerate() {
        bytes[i / 8] |= models::bit(phase, off, step, log_n, sd) << (7 - i % 8);
        hard[i / 8] |= b << (7 - i % 8)
    }
    p.correct(&bytes).or_else(|| {
        if bytes != hard {
            p.correct(&hard)
        } else {
            None
        }
    })
}
pub fn read(im: &RgbImage) -> Result<Vec<u8>> {
    let layout = Layout::new(im.width() as usize, im.height() as usize);
    let pixels = gray(im);
    let s = Signal::new(&layout, pixels.as_raw());
    if let Some(frame) = scan(&s, None) {
        return Ok(frame);
    }
    // Resampling softens fine detail. Compensate in the linear projections
    // instead of sharpening the user's photo or allocating more RGB copies.
    let smooth = image::imageops::blur(&pixels, 0.8);
    let low = Signal::new(&layout, smooth.as_raw());
    for gain in [0.5, 0.25, 0.85] {
        if let Some(frame) = scan(&s, Some((&low, gain))) {
            return Ok(frame);
        }
    }
    Err(INVALID)
}
fn scan(s: &Signal, compensate: Option<(&Signal, f64)>) -> Option<Vec<u8>> {
    let mut options = Vec::new();
    let mut projected = Vec::new();
    for (i, p) in PROFILES.iter().enumerate() {
        let (mut v, _) = s.project(p.bits());
        if let Some((low, gain)) = compensate {
            let (blurred, _) = low.project(p.bits());
            for (x, y) in v.iter_mut().zip(blurred) {
                *x += gain * (*x - y);
            }
        }
        for step in LEVELS {
            let metric = v
                .iter()
                .map(|&x| {
                    let a = x / step as f64;
                    (a - a.round_ties_even()).abs()
                })
                .sum::<f64>()
                / v.len() as f64;
            if metric <= 0.225 {
                options.push((metric, i, step))
            }
        }
        projected.push(v);
    }
    options.sort_by(|x, y| x.0.total_cmp(&y.0));
    for (_, i, step) in options {
        if let Some(frame) = extract(PROFILES[i], &projected[i], step) {
            // Protected data must still pass authenticated decryption in
            // unseal. For open frames we can already reject a bad checksum.
            if crate::packet::valid_candidate(&frame) {
                return Some(frame);
            }
        }
    }
    None
}
struct Job<'a> {
    image: &'a RgbImage,
    layout: Layout,
    profile: Profile,
    bits: Vec<u8>,
    norm: Vec<f64>,
    base: Vec<f64>,
    weights: Vec<f32>,
    limits: Vec<i16>,
    indices: Vec<usize>,
}
impl Job<'_> {
    fn render(&self, step: f32) -> RgbImage {
        let n = self.bits.len();
        let mut q = self.weights.clone();
        let mut mass = vec![0f64; n];
        let mut count = vec![0; n];
        for (j, &i) in self.indices.iter().enumerate() {
            if q[j] > 0. {
                count[i] += 1
            }
        }
        let goal: Vec<f64> = self
            .bits
            .iter()
            .enumerate()
            .map(|(i, &b)| {
                let b = b as f64;
                let d = step as f64;
                d * (b + 2. * ((self.base[i] / d - b) * 0.5).round_ties_even())
            })
            .collect();
        let residual = |actual: &[f64]| {
            goal.iter()
                .enumerate()
                .map(|(i, &t)| (t - actual[i]) * self.norm[i])
                .collect::<Vec<_>>()
        };
        let mut diff = residual(&self.base);
        let mut changes = vec![0f32; q.len()];
        for (j, &i) in self.indices.iter().enumerate() {
            if q[j] >= 0. && (count[i] as f64) < diff[i].abs() / (16. * 0.66) {
                q[j] = q[j].max(0.1)
            }
            mass[i] += q[j].max(0.) as f64
        }
        let mut result = self.image.clone();
        for cycle in 0..5 {
            let mut rng = Stream(121);
            let mut updated = Vec::with_capacity(changes.len());
            for (j, (src, dst)) in self
                .image
                .as_raw()
                .chunks_exact(3)
                .zip(result.chunks_exact_mut(3))
                .enumerate()
            {
                let i = self.indices[j];
                let r = (rng.next() >> 8) as f32 * (0.92 / 16777216.) + 0.04;
                changes[j] += q[j].max(0.)
                    * (sign(self.layout.ids[j]) as f32)
                    * (diff[i] / mass[i].max(1.)) as f32;
                let change =
                    ((changes[j] + r).floor() as i16).clamp(-self.limits[j], self.limits[j]);
                for c in 0..3 {
                    dst[c] = (src[c] as i16 + change).clamp(0, 255) as u8
                }
                updated.push(luma(dst))
            }
            let (after, _) = Signal::new(&self.layout, &updated).project(n);
            diff = residual(&after);
            if diff
                .iter()
                .enumerate()
                .all(|(i, d)| d.abs() / self.norm[i] < step as f64 * 0.2)
            {
                break;
            }
            if cycle >= 1 {
                mass.fill(0.);
                for (j, &i) in self.indices.iter().enumerate() {
                    if q[j] >= 0. && diff[i].abs() / self.norm[i] > step as f64 * 0.24 {
                        q[j] = q[j].max(0.12)
                    }
                    mass[i] += q[j].max(0.) as f64;
                }
            }
        }
        result
    }
    fn checks(&self, im: &RgbImage, step: f32, frame: &[u8]) -> bool {
        let (v, _) = Signal::new(&self.layout, gray(im).as_raw()).project(self.bits.len());
        extract(self.profile, &v, step).as_deref() == Some(frame)
    }
}
fn jpeg(
    im: &RgbImage,
    quality: u8,
    table: jpeg_encoder::QuantizationTableType,
) -> Result<RgbImage> {
    let mut data = Vec::new();
    let mut enc = jpeg_encoder::Encoder::new(&mut data, quality);
    enc.set_quantization_tables(table.clone(), table);
    enc.set_sampling_factor(jpeg_encoder::SamplingFactor::F_2_2);
    enc.encode(
        im.as_raw(),
        im.width() as u16,
        im.height() as u16,
        jpeg_encoder::ColorType::Rgb,
    )
    .map_err(|_| INVALID)?;
    Ok(image::load_from_memory(&data)
        .map_err(|_| INVALID)?
        .into_rgb8())
}
// Exercise the combined resize + JPEG channel. Keep the saved PNG at the
// original V14 geometry, including when a messenger would round an edge.
fn resize_score(job: &Job, im: &RgbImage, step: f32, frame: &[u8]) -> Result<(u8, usize)> {
    use image::imageops::{FilterType::Lanczos3, resize};
    use jpeg_encoder::QuantizationTableType::{Default, ImageMagick};
    let (w, h) = im.dimensions();
    let long = w.max(h);
    let limit = 1600.min((long * 900 + 512) / 1024);
    let scale = |d| (d * limit + long / 2) / long;
    let small = resize(im, scale(w), scale(h), Lanczos3);
    let mut passed = 0;
    let mut matches = 0;
    for (quality, table) in [(70, Default), (78, ImageMagick)] {
        let compressed = jpeg(&small, quality, table)?;
        let restored = resize(&compressed, w, h, Lanczos3);
        // Leave room for differences between JPEG implementations. Prefer
        // frames that do not already need most of the parity budget.
        let (values, _) =
            Signal::new(&job.layout, gray(&restored).as_raw()).project(job.bits.len());
        passed += (extract(job.profile, &values, step).as_deref() == Some(frame)) as u8;
        matches += values
            .iter()
            .zip(&job.bits)
            .filter(|(x, b)| ((**x / step as f64).round_ties_even() as i64 as u8 & 1) == **b)
            .count();
    }
    Ok((passed, matches))
}
pub fn write(im: &RgbImage, frame: &[u8]) -> Result<RgbImage> {
    let p = profile(frame.len()).ok_or(INVALID)?;
    let bits = p.protect(frame);
    let src = gray(im);
    let (weights, limits) = models::plan(im, &src);
    if !weights.iter().any(|&v| v > 0.) {
        return Err("This image is too uniform. Choose another photo.");
    }
    let layout = Layout::new(im.width() as usize, im.height() as usize);
    let indices = layout
        .ids
        .iter()
        .map(|k| (k & MASK) as usize % bits.len())
        .collect();
    let (base, norm) = Signal::new(&layout, src.as_raw()).project(bits.len());
    let job = Job {
        image: im,
        profile: p,
        layout,
        bits,
        base,
        norm,
        weights,
        limits,
        indices,
    };
    let mut best = None;
    for step in LEVELS {
        let candidate = job.render(step);
        if !job.checks(&candidate, step, frame) {
            continue;
        }
        // Prefer the first (least intense) candidate that passes both tests.
        // Never sacrifice the previous JPEG score to improve resized copies.
        let resized = resize_score(&job, &candidate, step, frame)?;
        if matches!(best, Some(((14, previous), _)) if previous >= resized) {
            continue;
        }
        let mut count = 0;
        // A small margin below Q60 accounts for differences between JPEG encoders.
        for quality in [75, 70, 65, 60, 57, 55] {
            let compressed = jpeg(
                &candidate,
                quality,
                jpeg_encoder::QuantizationTableType::Default,
            )?;
            if job.checks(&compressed, step, frame) {
                count += if quality >= 60 { 3 } else { 1 };
            }
        }
        if count == 14 && resized == (2, 2 * job.bits.len()) {
            return Ok(candidate);
        }
        let score = (count, resized);
        if best.as_ref().is_none_or(|(old, _)| score > *old) {
            best = Some((score, candidate))
        }
    }
    best.map(|(_, im)| im)
        .ok_or("Could not verify the output. Try another image.")
}
