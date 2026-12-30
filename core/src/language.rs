//! Byte, short phrase, packed-letter and V13 English arithmetic coding.
use crate::{INVALID, Result};
use flate2::read::GzDecoder;
use std::{collections::HashMap, sync::LazyLock};
static QUICK: LazyLock<Vec<String>> =
    LazyLock::new(|| serde_json::from_str(include_str!("../resources/quick13.json")).unwrap());
static ABC: LazyLock<Vec<u8>> = LazyLock::new(|| {
    (33u8..127)
        .filter(|b| !b.is_ascii_uppercase())
        .chain([0])
        .collect()
});
type Counts = HashMap<String, Vec<(usize, u64)>>;
static COUNTS: LazyLock<Counts> = LazyLock::new(|| {
    let raw = GzDecoder::new(&include_bytes!("../resources/context13.json.gz")[..]);
    let rows: HashMap<String, HashMap<String, u64>> = serde_json::from_reader(raw).unwrap();
    rows.into_iter()
        .map(|(k, r)| {
            (
                k,
                r.into_iter()
                    .map(|(c, v)| (ABC.iter().position(|b| *b == c.as_bytes()[0]).unwrap(), v))
                    .collect(),
            )
        })
        .collect()
});
fn distribution(ctx: &str) -> Vec<u64> {
    let mut f = vec![1. / ABC.len() as f64; ABC.len()];
    for j in (0..=4).rev() {
        let Some(row) = COUNTS.get(&ctx[j..]) else {
            continue;
        };
        let m = 8. + row.len() as f64 * 0.6;
        let s = m + row.iter().map(|x| x.1).sum::<u64>() as f64;
        for x in &mut f {
            *x *= m
        }
        for &(i, n) in row {
            f[i] += n as f64
        }
        for x in &mut f {
            *x /= s
        }
    }
    let mut c = vec![0];
    for x in f {
        c.push(c.last().unwrap() + ((x * 16384.).round_ties_even() as u64).max(1))
    }
    c
}
const HALF: u64 = 1 << 31;
const Q: u64 = 1 << 30;
struct Interval {
    low: u64,
    high: u64,
}
impl Interval {
    fn new() -> Self {
        Self {
            low: 0,
            high: (1 << 32) - 1,
        }
    }
    fn narrow(&mut self, c: &[u64], i: usize) {
        let s = self.high - self.low + 1;
        self.high = self.low + s * c[i + 1] / c[c.len() - 1] - 1;
        self.low += s * c[i] / c[c.len() - 1];
    }
    fn advance(&mut self) -> Option<u64> {
        let base = if self.high < HALF {
            0
        } else if self.low >= HALF {
            HALF
        } else if self.low >= Q && self.high < 3 * Q {
            Q
        } else {
            return None;
        };
        self.low = 2 * (self.low - base);
        self.high = 2 * (self.high - base) + 1;
        Some(base)
    }
}
fn pack(bits: &[u8]) -> Vec<u8> {
    bits.chunks(8)
        .map(|p| {
            p.iter()
                .enumerate()
                .fold(0, |acc, (j, b)| acc | (b << (7 - j)))
        })
        .collect()
}
fn arithmetic(t: &str) -> Option<Vec<u8>> {
    if !t.bytes().all(|b| ABC.contains(&b)) {
        return None;
    }
    let ctx = format!("    {t}");
    let mut v = Interval::new();
    let mut bits = Vec::new();
    let mut pending = 0;
    for (j, b) in t.bytes().chain([0]).enumerate() {
        let c = distribution(&ctx[j..j + 4]);
        v.narrow(&c, ABC.iter().position(|a| *a == b)?);
        while let Some(off) = v.advance() {
            if off == Q {
                pending += 1;
                continue;
            }
            let bit = (off == HALF) as u8;
            bits.push(bit);
            bits.extend(std::iter::repeat_n(1 - bit, pending));
            pending = 0;
        }
    }
    let bit = (v.low >= Q) as u8;
    bits.push(bit);
    bits.extend(std::iter::repeat_n(1 - bit, pending + 1));
    Some(pack(&bits))
}
fn expand(payload: &[u8]) -> Result<String> {
    let mut bits = payload
        .iter()
        .flat_map(|b| (0..8).rev().map(move |k| (b >> k) & 1))
        .chain(std::iter::repeat(0));
    let mut code = bits
        .by_ref()
        .take(32)
        .fold(0u64, |acc, b| 2 * acc + b as u64);
    let mut v = Interval::new();
    let mut ctx = String::from("    ");
    for _ in 0..=256 {
        let d = distribution(&ctx[ctx.len() - 4..]);
        let val = ((code - v.low + 1) * d[d.len() - 1] - 1) / (v.high - v.low + 1);
        let i = d.partition_point(|&x| x <= val) - 1;
        let b = ABC[i];
        if b == 0 {
            let t = ctx.split_off(4);
            return if arithmetic(&t).as_deref() == Some(payload) {
                Ok(t)
            } else {
                Err(INVALID)
            };
        }
        ctx.push(b as char);
        v.narrow(&d, i);
        while let Some(off) = v.advance() {
            code = 2 * (code - off) + bits.next().unwrap() as u64
        }
    }
    Err(INVALID)
}
pub fn compress(t: &str) -> (u8, Vec<u8>) {
    if t.len() > 1
        && let Some(i) = QUICK.iter().position(|x| x == t)
    {
        return (1, vec![i as u8]);
    }
    let mut best = (0, t.as_bytes().to_vec());
    if t.bytes().all(|x| x.is_ascii_lowercase()) {
        let bits: Vec<_> = t
            .bytes()
            .flat_map(|b| (0..5).rev().map(move |i| ((b - b'a') >> i) & 1))
            .chain([1])
            .collect();
        let data = pack(&bits);
        if data.len() < best.1.len() {
            best = (2, data)
        }
    }
    if best.1.len() > 1
        && let Some(data) = arithmetic(t)
        && data.len() < best.1.len()
    {
        best = (3, data)
    }
    best
}
pub fn decompress(mode: u8, x: &[u8]) -> Result<String> {
    if x.is_empty() || x.len() > 256 {
        return Err(INVALID);
    }
    let t = match mode {
        0 => std::str::from_utf8(x).map_err(|_| INVALID)?.to_owned(),
        1 if x.len() == 1 => QUICK.get(x[0] as usize).ok_or(INVALID)?.clone(),
        2 => {
            let mut bits: Vec<_> = x
                .iter()
                .flat_map(|b| (0..8).rev().map(move |i| (b >> i) & 1))
                .collect();
            let n = bits.iter().rposition(|b| *b == 1).ok_or(INVALID)?;
            if n % 5 != 0 || n > 1280 || bits.len() - n > 8 {
                return Err(INVALID);
            }
            bits.truncate(n);
            let mut out = String::new();
            for p in bits.chunks(5) {
                let code = p.iter().fold(0, |acc, &b| 2 * acc + b);
                if code > 25 {
                    return Err(INVALID);
                }
                out.push((code + b'a') as char)
            }
            out
        }
        3 => expand(x)?,
        _ => return Err(INVALID),
    };
    if crate::words::normalized(&t)?.0 != t {
        return Err(INVALID);
    }
    Ok(t)
}
