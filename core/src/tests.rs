use super::*;
use image::{Rgb, RgbImage};
fn cover() -> Vec<u8> {
    let mut image = RgbImage::new(1024, 1024);
    for (x, y, p) in image.enumerate_pixels_mut() {
        let t = ((x * 29 + y * 17 + x * y / 127) % 127) as u8;
        *p = Rgb([t + 50, (x % 217) as u8, 220 - t]);
    }
    let mut data = Cursor::new(Vec::new());
    image.write_to(&mut data, ImageFormat::Png).unwrap();
    data.into_inner()
}
#[test]
fn normalization_and_size() {
    assert_eq!(
        words::normalized(" LUISA  I\nLOVE You ").unwrap(),
        ("luisailoveyou".into(), "luisa i love you".into())
    );
    assert!(words::normalized("").is_err());
    assert!(words::normalized(" \t").is_err());
    assert!(words::normalized(&"a".repeat(256)).is_ok());
    assert!(words::normalized(&"a".repeat(257)).is_err());
    assert!(words::normalized(&"é".repeat(129)).is_err())
}
#[test]
fn frame_cases() {
    for s in [
        "we came together",
        "we came to get her",
        "i go there every day",
        "i got here every day",
        "Luisa I LOVE you",
        "hello 🤗 world",
        "hEllo",
        "OK",
        "A",
        "brb my phone is dying",
        "W A Y",
        "8 pm",
        "Hey, Alex!",
        "i'm 23. you?",
        "a _/ ?",
        "now here",
        "nowhere",
    ] {
        let frame = packet::seal(s, "").unwrap();
        let r = packet::unseal(&frame, "").unwrap();
        assert_eq!(r.text, words::normalized(s).unwrap().1);
        assert!(packet::unseal(&frame, "unexpected").is_err());
        let mut bad = frame.clone();
        bad[3] ^= 1;
        assert!(packet::unseal(&bad, "").is_err());
    }
}
#[test]
fn secure_frame_cases() {
    let frame = packet::seal("we came to get her", " A☀").unwrap();
    assert_ne!(frame, packet::seal("we came to get her", " A☀").unwrap());
    assert_eq!(
        packet::unseal(&frame, " A☀").unwrap().text,
        "we came to get her"
    );
    assert!(packet::unseal(&frame, "A☀").is_err());
    assert!(packet::unseal(&frame, "").is_err());
    let mut bad = frame;
    bad[20] ^= 1;
    assert!(packet::unseal(&bad, " A☀").is_err());
}
#[test]
fn every_length() {
    for n in 1..=256 {
        let text = (0..n)
            .map(|i| ((i * 37 % 26) as u8 + b'a') as char)
            .map(|c| c.to_string())
            .collect::<Vec<_>>()
            .join(" ");
        let frame = packet::seal(&text, "").unwrap();
        assert!(packet::profile(frame.len()).is_some());
        assert_eq!(packet::unseal(&frame, "").unwrap().text, text)
    }
}
#[test]
fn correction_capacity() {
    for p in packet::PROFILES {
        let sample = (0..p.0)
            .map(|i| i as u8)
            .take(p.0 - p.1)
            .collect::<Vec<_>>();
        let mut protected = reed_solomon::Encoder::new(p.1).encode(&sample).to_vec();
        protected[0] ^= 1;
        assert_eq!(
            reed_solomon::Decoder::new(p.1)
                .correct(&protected, None)
                .unwrap()
                .data(),
            sample
        )
    }
}
#[test]
fn full_image() {
    let image = cover();
    assert!(decode(&image, "").is_err());
    let writing = Import {
        budget: 512 * MIB,
        reading: false,
    };
    let reading = Import {
        reading: true,
        ..writing
    };
    assert_eq!(prepare(&image, reading), Err(NO_MESSAGE));
    let prepared = prepare(&image, writing).unwrap();
    assert_eq!(prepared[0], 0);
    assert_eq!(load(&prepared[1..]).unwrap(), load(&image).unwrap());
    for (s, key) in [("OK", ""), ("we came to get her", "private")] {
        let png = encode(&prepared[1..], s, key).unwrap();
        let chosen = prepare(&png, reading).unwrap();
        assert_eq!(chosen[0], u8::from(!key.is_empty()));
        let v: serde_json::Value =
            serde_json::from_slice(&decode(&chosen[1..], key).unwrap()).unwrap();
        assert_eq!(v["reading"], s.to_lowercase());
        assert_eq!(v["protected"], !key.is_empty());
        assert!(decode(&png, "wrong").is_err());
    }
}
#[test]
fn import_limits() {
    let rich = Import {
        budget: 1024 * MIB,
        reading: false,
    };
    let tight = Import {
        budget: 180 * MIB,
        ..rich
    };
    assert!(rich.check(56 * MIB, 8000, 6000, false).is_ok());
    assert_eq!(tight.check(56 * MIB, 8000, 6000, false), Err(MEMORY));
    assert!(tight.check(2 * MIB, 1024, 1440, false).is_ok());
    assert!(rich.check(5 * MIB, 8000, 8000, true).is_err());
    let read = Import {
        reading: true,
        ..rich
    };
    assert!(read.check(3 * MIB, 1536, 1024, false).is_ok());
    for (w, h) in [(1536, 1023), (1599, 900), (900, 1600), (1800, 3200)] {
        assert!(read.check(3 * MIB, w, h, false).is_ok());
    }
    assert_eq!(read.check(10 * MIB, 8000, 8000, false), Err(TOO_BIG));
    assert_eq!(
        Import {
            reading: true,
            ..tight
        }
        .check(56 * MIB, 8000, 6000, false),
        Err(MEMORY)
    );
    assert!(packet::needs_password(&[]).is_err());
    assert!(packet::needs_password(&[0xe4, 0, 1]).is_err());
}
#[test]
fn resized_messenger_photos() {
    use image::imageops::{FilterType, resize};
    let reading = Import {
        budget: 320 * MIB,
        reading: true,
    };
    let base = load(&cover()).unwrap();
    for (w, h, password) in [(1599, 900, "test only"), (900, 1600, "")] {
        let portrait = h > w;
        let (a, b) = if portrait { (1024, 1820) } else { (1820, 1024) };
        let src = resize(&base, a, b, FilterType::Triangle);
        let plain = append_png(&src, vec![]).unwrap();
        let png = encode(&plain, "meet at noon", password).unwrap();
        let small = resize(&load(&png).unwrap(), w, h, FilterType::Lanczos3);
        let mut jpeg = vec![];
        image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpeg, 88)
            .encode_image(&small)
            .unwrap();
        let photo = prepare(&jpeg, reading).unwrap();
        assert_eq!(photo[0] != 0, !password.is_empty());
        // Neighboring sizes can decode the same frame. The recovered text
        // and password must match even when rounding differs by one pixel.
        let (rw, rh) = load(&photo[1..]).unwrap().dimensions();
        assert_eq!(rw.min(rh), 1024);
        assert!(rw.abs_diff(a) <= 1 && rh.abs_diff(b) <= 1);
        let direct = read(&jpeg, password).unwrap();
        assert_eq!(direct.text, "meet at noon");
        assert_eq!(read(&photo[1..], password).unwrap().text, direct.text);
        assert!(decode(&photo[1..], "incorrect").is_err());
    }
    let negative = resize(&base, 900, 1600, FilterType::Triangle);
    assert_eq!(
        prepare(&append_png(&negative, vec![]).unwrap(), reading),
        Err(RESIZED)
    );
}
#[test]
fn invalid_inputs() {
    for data in [&b"random bytes"[..], &[0; 400], &[]] {
        assert!(decode(data, "").is_err());
        assert!(preview(data).is_err())
    }
    assert!(dimensions(1024, 4000).is_err());
    assert!(dimensions(8000, 8000).is_err())
}
#[test]
fn report_words() {
    let Ok(f) = std::env::var("SG_EVAL") else {
        return;
    };
    let text = std::fs::read_to_string(f).unwrap();
    let mut ok = 0;
    let mut total = 0;
    let mut extra = 0;
    let mut hinted = 0;
    let mut right = 0;
    for s in text.lines() {
        if s.starts_with('#') {
            println!("{s}");
            ok = 0;
            total = 0;
            extra = 0;
            hinted = 0;
            right = 0;
            continue;
        }
        let (raw, truth) = words::normalized(s).unwrap();
        let pred = words::predict(&raw);
        total += 1;
        ok += (pred.best == truth) as usize;
        let f = packet::seal(s, "").unwrap();
        let h = f.len() - 7 - language::compress(&raw).1.len();
        extra += h;
        hinted += (h > 0) as usize;
        right += (packet::unseal(&f, "").unwrap().text == truth) as usize;
        if matches!(total, 40 | 80 | 5000) {
            println!("N={total} guessed={ok} sent={right} corrections={hinted} bytes={extra}")
        }
    }
}
