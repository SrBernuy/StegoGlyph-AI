//! English segmentation is presentation, never a substitute for verified message bytes.
//! Quantized scores + a fixed tie-break give the sender and reader the same prediction.
use crate::{INVALID, Result};
use flate2::read::GzDecoder;
use std::{collections::HashMap, io::Read, sync::LazyLock};

struct Dict {
    index: HashMap<String, u16>,
    base: Vec<(i32, i32)>,
    pairs: HashMap<(u16, u16), i32>,
}
static DICT: LazyLock<Dict> = LazyLock::new(|| {
    let mut v = vec![];
    GzDecoder::new(&include_bytes!("../resources/english.bin.gz")[..])
        .read_to_end(&mut v)
        .unwrap();
    let mut s = &v[..];
    fn int(s: &mut &[u8]) -> i32 {
        let (a, b) = s.split_at(4);
        *s = b;
        i32::from_le_bytes(a.try_into().unwrap())
    }
    let mut d = Dict {
        index: HashMap::new(),
        base: vec![],
        pairs: HashMap::new(),
    };
    for i in 0..int(&mut s) {
        let n = s[0] as usize;
        s = &s[1..];
        d.base.push((int(&mut s), int(&mut s)));
        d.index
            .insert(std::str::from_utf8(&s[..n]).unwrap().into(), i as u16);
        s = &s[n..];
    }
    while !s.is_empty() {
        let a = int(&mut s) as u32;
        d.pairs.insert((a as u16, (a >> 16) as u16), int(&mut s));
    }
    d
});
const UNKNOWN: u16 = u16::MAX;
impl Dict {
    fn score(&self, a: u16, b: u16, n: usize) -> i32 {
        if let Some(&v) = self.pairs.get(&(a, b)) {
            return v;
        }
        let unigram = self
            .base
            .get(b as usize)
            .map(|p| p.0)
            .unwrap_or(-12288 - 1638 * n as i32);
        unigram + self.base.get(a as usize).map(|p| p.1).unwrap_or_default()
    }
}
#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
struct State {
    points: i32,
    word: u16,
    cuts: [u8; 32],
    unknown: bool,
}
fn flip(mask: &mut [u8; 32], i: usize) {
    mask[i / 8] ^= 1 << (i % 8)
}
fn wordbreak(mask: &[u8; 32], i: usize) -> bool {
    mask[i / 8] & (1 << (i % 8)) != 0
}
fn apply(text: &str, mask: &[u8; 32]) -> String {
    let mut out = String::new();
    for (i, c) in text.char_indices() {
        if i > 0 && wordbreak(mask, i) {
            out.push(' ')
        }
        out.push(c)
    }
    out
}
pub struct Guess {
    pub best: String,
    pub alt: String,
    pub uncertain: bool,
    mask: [u8; 32],
}
pub fn predict(text: &str) -> Guess {
    let d = &*DICT;
    let mut beam = vec![Vec::<State>::new(); text.len() + 1];
    beam[0].push(State {
        points: 0,
        word: d.index["^"],
        cuts: [0; 32],
        unknown: false,
    });
    for (i, c) in text.char_indices() {
        let mut before = std::mem::take(&mut beam[i]);
        before.sort_unstable_by(|a, b| b.cmp(a));
        before.truncate(6);
        for j in i + 1..=(i + 19).min(text.len()) {
            let Some(token) = text.get(i..j) else {
                continue;
            };
            let mut word = d.index.get(token).copied().unwrap_or(UNKNOWN);
            if token == "^" || token == "$" {
                word = UNKNOWN
            }
            let punct = !c.is_ascii_alphanumeric() && c != '\'';
            if punct && j - i > c.len_utf8() {
                break;
            }
            if !punct
                && !token
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b == b'\'')
            {
                break;
            }
            if word == UNKNOWN
                && !punct
                && token
                    .bytes()
                    .any(|b| b.is_ascii_digit() != c.is_ascii_digit())
            {
                continue;
            }
            for p in &before {
                let mut s = *p;
                let prev = text[..i].chars().next_back();
                if i > 0
                    && (!punct || matches!(c, '(' | '['))
                    && !matches!(prev, Some('(' | '[' | '-' | '/'))
                {
                    flip(&mut s.cuts, i)
                }
                s.points += if punct {
                    -2048
                } else {
                    d.score(p.word, word, j - i)
                };
                s.unknown |= word == UNKNOWN && !punct;
                s.word = if punct { d.index["^"] } else { word };
                beam[j].push(s)
            }
        }
    }
    let mut results = beam.pop().unwrap();
    for cand in &mut results {
        cand.points += d.score(cand.word, d.index["$"], 1)
    }
    results.sort_unstable_by(|a, b| b.cmp(a));
    let best = results[0];
    let other = results.iter().find(|r| r.cuts != best.cuts);
    let ambiguous = other.is_some_and(|r| best.points - r.points < 4500);
    Guess {
        best: apply(text, &best.cuts),
        alt: other
            .filter(|_| ambiguous)
            .map(|r| apply(text, &r.cuts))
            .unwrap_or_default(),
        uncertain: best.unknown || ambiguous,
        mask: best.cuts,
    }
}

pub fn normalized(input: &str) -> Result<(String, String)> {
    let spaced = input
        .split_whitespace()
        .map(str::to_lowercase)
        .collect::<Vec<_>>()
        .join(" ");
    let text = spaced.replace(' ', "");
    if text.is_empty() || text.len() > 256 || text.chars().any(|c| c.is_control()) {
        return Err("Enter a message of 1–256 bytes after removing spaces.");
    }
    Ok((text, spaced))
}

// 0: no original spaces. 1: the proposed cuts were correct.
// 2: sparse XOR positions. 3: bitmap of the original cuts for uncommon patterns.
pub fn corrections(raw: &str, spaced: &str) -> (u8, Vec<u8>) {
    if raw == spaced {
        return (0, vec![]);
    }
    let g = predict(raw);
    if g.best == spaced {
        return (1, vec![]);
    }
    let mut mask = [0; 32];
    let mut n = 0;
    for w in spaced.split_whitespace() {
        if n > 0 {
            flip(&mut mask, n)
        }
        n += w.len()
    }
    let changes: Vec<u8> = (1..raw.len())
        .filter(|&i| wordbreak(&mask, i) != wordbreak(&g.mask, i))
        .map(|i| i as u8)
        .collect();
    let (mode, mut hints) = if changes.len() < n.div_ceil(8) {
        (2, changes)
    } else {
        (3, mask[..n.div_ceil(8)].to_vec())
    };
    hints.insert(0, hints.len() as u8);
    (mode, hints)
}
pub fn restore(raw: &str, mode: u8, hints: &[u8]) -> Result<String> {
    if mode == 0 {
        return Ok(raw.to_owned());
    }
    let mut mask = if mode == 3 {
        [0; 32]
    } else {
        predict(raw).mask
    };
    match mode {
        1 if hints.is_empty() => (),
        2 if !hints.is_empty() && hints.windows(2).all(|w| w[0] < w[1]) => {
            for &k in hints {
                if k == 0 || k as usize >= raw.len() || !raw.is_char_boundary(k as usize) {
                    return Err(INVALID);
                }
                flip(&mut mask, k as usize)
            }
        }
        3 if hints.len() == raw.len().div_ceil(8) => mask[..hints.len()].copy_from_slice(hints),
        _ => return Err(INVALID),
    }
    if (0..256)
        .any(|i| wordbreak(&mask, i) && (i == 0 || i >= raw.len() || !raw.is_char_boundary(i)))
    {
        return Err(INVALID);
    }
    let spaced = apply(raw, &mask);
    if !spaced.contains(' ') {
        return Err(INVALID);
    }
    Ok(spaced)
}
