//! Version 14. Byte 0 identifies V14, format of word boundaries, protection and text codec.
//! Bytes 1..3 contain the payload size in network byte order.
use crate::{INVALID, Result, language, words};
use aes_siv::{
    Aes256SivAead, Nonce,
    aead::{Aead, KeyInit, Payload},
};
use argon2::{Algorithm, Argon2, Params, Version};
use zeroize::Zeroizing;

pub struct Reading {
    pub raw: String,
    pub text: String,
    pub encrypted: bool,
    pub stored_breaks: bool,
}
fn cipher(pass: &str, salt: &[u8]) -> Result<Aes256SivAead> {
    let conf = Params::new(65536, 3, 4, Some(64)).map_err(|_| INVALID)?;
    let mut k = Zeroizing::new([0u8; 64]);
    Argon2::new(Algorithm::Argon2id, Version::V0x13, conf)
        .hash_password_into(pass.as_bytes(), salt, &mut k[..])
        .map_err(|_| INVALID)?;
    Aes256SivAead::new_from_slice(&k[..]).map_err(|_| INVALID)
}
fn aad(h: &[u8]) -> Vec<u8> {
    [b"StegoGlyph/14/Detail\0" as &[u8], h].concat()
}
pub fn seal(input: &str, pass: &str) -> Result<Vec<u8>> {
    let (t, spaced) = words::normalized(input)?;
    let (hint, mut data) = words::corrections(&t, &spaced);
    let (mode, compressed) = language::compress(&t);
    data.extend(compressed);
    let n = data.len() as u16;
    let mut p = vec![
        0xe0 | (hint << 3) | ((!pass.is_empty() as u8) << 2) | mode,
        (n >> 8) as u8,
        n as u8,
    ];
    if pass.is_empty() {
        p.extend(data);
        p.extend(crc32fast::hash(&p).to_be_bytes());
    } else {
        let mut salt = [0u8; 16];
        getrandom::fill(&mut salt).map_err(|_| "No secure randomness available.")?;
        let msg = Zeroizing::new(data);
        let ad = aad(&p);
        let enc = cipher(pass, &salt)?
            .encrypt(
                &Nonce::from(salt),
                Payload {
                    msg: &msg,
                    aad: &ad,
                },
            )
            .map_err(|_| INVALID)?;
        p.extend(salt);
        p.extend(enc);
    }
    Ok(p)
}
pub fn length(data: &[u8]) -> Option<usize> {
    if data.len() < 3 || data[0] & 0xe0 != 0xe0 {
        return None;
    }
    let n = u16::from_be_bytes([data[1], data[2]]) as usize;
    (1..=289)
        .contains(&n)
        .then_some(n + if data[0] & 4 == 0 { 7 } else { 35 })
}
// A routing hint for the password field. Authentication still runs in unseal.
pub fn needs_password(p: &[u8]) -> Result<bool> {
    if length(p) != Some(p.len()) {
        return Err(INVALID);
    }
    Ok(p[0] & 4 != 0)
}
pub fn valid_candidate(p: &[u8]) -> bool {
    match needs_password(p) {
        Ok(true) => true,
        Ok(false) => valid_checksum(p),
        Err(_) => false,
    }
}
fn valid_checksum(p: &[u8]) -> bool {
    let m = p.len() - 4;
    crc32fast::hash(&p[..m]).to_be_bytes() == p[m..]
}
pub fn unseal(p: &[u8], pass: &str) -> Result<Reading> {
    let encrypted = needs_password(p)?;
    let data = Zeroizing::new(if encrypted {
        if pass.is_empty() {
            return Err("This message needs a password.");
        }
        let salt: [u8; 16] = p[3..19].try_into().unwrap();
        cipher(pass, &salt)?
            .decrypt(
                &Nonce::from(salt),
                Payload {
                    msg: &p[19..],
                    aad: &aad(&p[..3]),
                },
            )
            .map_err(|_| INVALID)?
    } else {
        let m = p.len() - 4;
        if !valid_checksum(p) {
            return Err(INVALID);
        }
        if !pass.is_empty() {
            return Err("This image has no password. Clear the password to read it.");
        }
        p[3..m].to_vec()
    });
    let mode = (p[0] >> 3) & 3;
    let (hint, bytes) = if mode >= 2 {
        let n = data[0] as usize;
        if n > 32 || n + 1 >= data.len() {
            return Err(INVALID);
        }
        (&data[1..=n], &data[1 + n..])
    } else {
        (&[][..], &data[..])
    };
    let raw = language::decompress(p[0] & 3, bytes)?;
    let text = words::restore(&raw, mode, hint)?;
    Ok(Reading {
        raw,
        text,
        encrypted,
        stored_breaks: mode > 0,
    })
}

// (codeword length, parity bytes, number of codewords)
#[derive(Copy, Clone, PartialEq, Eq)]
pub struct Profile(pub usize, pub usize, pub usize);
pub const PROFILES: [Profile; 10] = [
    Profile(12, 4, 1),
    Profile(24, 8, 1),
    Profile(36, 10, 1),
    Profile(48, 12, 1),
    Profile(80, 20, 1),
    Profile(128, 32, 1),
    Profile(192, 48, 1),
    Profile(255, 64, 1),
    Profile(200, 50, 2),
    Profile(216, 54, 2),
];
pub fn profile(n: usize) -> Option<Profile> {
    PROFILES
        .into_iter()
        .find(|&Profile(l, p, b)| n <= (l - p) * b)
}
impl Profile {
    pub fn bits(self) -> usize {
        self.0 * self.2 * 8
    }
    pub fn protect(self, data: &[u8]) -> Vec<u8> {
        let Profile(l, p, b) = self;
        let mut src = data.to_vec();
        src.resize((l - p) * b, 0);
        let encoder = reed_solomon::Encoder::new(p);
        let mut bits = Vec::with_capacity(self.bits());
        for block in src.chunks(l - p) {
            let code = encoder.encode(block);
            for &v in code.iter() {
                for j in (0..8).rev() {
                    bits.push(v >> j & 1)
                }
            }
        }
        bits
    }
    pub fn correct(self, bytes: &[u8]) -> Option<Vec<u8>> {
        let Profile(l, p, b) = self;
        if bytes.len() != l * b {
            return None;
        }
        let decoder = reed_solomon::Decoder::new(p);
        let mut data = Vec::with_capacity((l - p) * b);
        for block in bytes.chunks(l) {
            let repaired = decoder.correct(block, None).ok()?;
            data.extend_from_slice(repaired.data());
        }
        let n = length(&data)?;
        if profile(n) != Some(self) || data.get(n..)?.iter().any(|&v| v != 0) {
            return None;
        }
        data.truncate(n);
        Some(data)
    }
}
