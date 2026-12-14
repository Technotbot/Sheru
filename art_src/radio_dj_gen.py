"""Radio DJ links and fake ads for the car radio (audio/radio/dj/<id>.ogg).

Every voice is synthetic: Kokoro-82M (Apache-2.0) Hindi voices, reshaped per
DJ with pitch/tempo so each station has its own host. No real person's voice
is cloned or imitated. Lines are written in Devanagari because the Hindi
phonemizer reads it far more cleanly than Roman Hindi.

Each clip sits on a quiet bed of its own station's music, then
data/radio.json places it after a song ("after_<song>:<clip>").

Usage: python3 art_src/radio_dj_gen.py [kokoro_dir]   (default /root/tts)
"""
import os, sys, subprocess, tempfile
import numpy as np
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KDIR = sys.argv[1] if len(sys.argv) > 1 else "/root/tts"
OUT = os.path.join(ROOT, "audio", "radio", "dj")
SR = 32000

# host: kokoro voice, speed, pitch factor (1.0 = as is)
HOSTS = {
    "tapori": ("hm_psi", 1.08, 1.04),
    "pinky": ("hf_alpha", 1.02, 1.03),
    "bunty": ("hm_omega", 1.12, 1.06),
    "barkha": ("hf_beta", 0.9, 0.97),
    "noor": ("hm_omega", 0.84, 0.9),
    "ad_male": ("hm_psi", 1.0, 0.96),
}

# id: (station, host, after song, text). Names in lines avoid the hero's
# name so the swappable backup cast still works.
CLIPS = {
    "bb_hello": ("bambaiyya_beats", "tapori", "bambaiyya_beats_1",
        "बम्बई! ये है बम्बैया बीट्स, अट्ठानवे पॉइंट तीन. मैं हूँ एमसी टपोरी. गाड़ी का शीशा नीचे कर, आवाज़ ऊपर कर. अपुन की गली, अपुन का गाना!"),
    "bb_gossip": ("bambaiyya_beats", "tapori", "bambaiyya_beats_2",
        "ताज़ा खबर, सीधा गली से. सुना है कुत्ता गैंग आजकल दादर मार्केट में हफ़्ता माँग रहा है. भाई लोग, संभल के. और एक नया टैक्सी वाला घूम रहा है... जेब में सैंतालीस रुपये, पर चलता ऐसे है जैसे शहर उसका हो."),
    "ad_ghop": ("bambaiyya_beats", "ad_male", "bambaiyya_beats_3",
        "घोप घोप कोला! एक घूँट, और दिमाग़ में बिलियन ट्रिलियन बुलबुले. घोप घोप कोला. प्यास बुझाए, औक़ात बढ़ाए."),
    "fm_hello": ("filmy_masala", "pinky", "filmy_masala_1",
        "नमस्ते मुंबई! आप सुन रहे हैं फ़िल्मी मसाला, इक्यानवे पॉइंट एक, और मैं हूँ आपकी आरजे पिंकी. पुराने गाने, नए दिल. चलो, अगला गाना!"),
    "fm_meera": ("filmy_masala", "pinky", "filmy_masala_2",
        "आज की फ़रमाइश आई है मरीन ड्राइव से. मीरा जी कहती हैं, ये गाना उस इंसान के लिए, जो हर शाम भुट्टा लेकर आता है, पर दिल की बात कभी नहीं कहता. ओहो! सुन रहे हो ना, भुट्टे वाले हीरो?"),
    "ad_gold": ("filmy_masala", "ad_male", "filmy_masala_3",
        "गोल्ड सर्किल ज्वेलर्स. फ़ॉक्स सेठ की गारंटी. सोना असली, और भाव? वो भी असली. ज़वेरी बाज़ार, सुबह दस से रात दस."),
    "dd_hello": ("dhol_dhamaka", "bunty", "dhol_dhamaka_1",
        "बल्ले बल्ले! ढोल धमाका, एक सौ चार पॉइंट सात! मैं हूँ बंटी, और शादी का सीज़न चालू है. बारात में नाचो, गाड़ी में नाचो, बस ट्रैफ़िक में मत नाचो!"),
    "ad_dhaba": ("dhol_dhamaka", "bunty", "dhol_dhamaka_2",
        "भूख लगी? संडू का ढाबा! बटर चिकन ऐसा कि उँगलियाँ चाटते रह जाओ. और गाड़ी ख़राब हो, तो पीछे गैराज भी है. संडू का ढाबा. पेट भी भरे, गाड़ी भी चले."),
    "ml_hello": ("monsoon_lofi", "barkha", "monsoon_lofi_1",
        "बारिश की बूँदें, खिड़की पे धुंध, और मॉनसून लोफ़ी, तिरानवे पॉइंट पाँच. मैं हूँ बरखा. धीरे चलाइए. सड़कें गीली हैं, और शहर थोड़ा उदास."),
    "ml_traffic": ("monsoon_lofi", "barkha", "monsoon_lofi_2",
        "ट्रैफ़िक अपडेट. हिंदमाता पे फिर पानी भर गया है, और सी लिंक पे लंबी लाइन. घर जल्दी पहुँचना है? बस गाना सुनिए. जल्दी तो वैसे भी नहीं पहुँचेंगे."),
    "sr_hello": ("sufi_raat", "noor", "sufi_raat_1",
        "सूफ़ी रात, सौ पॉइंट एक. मैं हूँ उस्ताद नूर. रात लंबी है, और दिल की बातें उससे भी लंबी."),
    "sr_sabr": ("sufi_raat", "noor", "sufi_raat_2",
        "एक बात याद रखना, बेटा. शेर की पहचान उसकी दहाड़ से नहीं, उसके सब्र से होती है. और जो खो गया, वो खोया नहीं. बस रास्ता भूल गया है."),
}


def shape(wav, sr, speed_pitch):
    """Pitch-shift with ffmpeg rubberband (tempo kept), resample to SR."""
    with tempfile.TemporaryDirectory() as td:
        a, b = os.path.join(td, "a.wav"), os.path.join(td, "b.wav")
        sf.write(a, wav, sr)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", a, "-af",
                        f"rubberband=pitch={speed_pitch},highpass=f=90,acompressor=threshold=-18dB:ratio=3:attack=5:release=80",
                        "-ar", str(SR), "-ac", "1", b], check=True)
        out, _ = sf.read(b, dtype="float32")
    return out


def bed(station, n):
    """A quiet loop of the station's own first song under the voice."""
    p = os.path.join(ROOT, "audio", "radio", station + "_1.ogg")
    a, sr = sf.read(p, dtype="float32")
    if a.ndim == 1:
        a = np.stack([a, a], 1)
    if sr != SR:
        from scipy.signal import resample_poly
        a = resample_poly(a, SR, sr, axis=0).astype(np.float32)
    start = int(8 * SR)
    seg = a[start:start + n]
    if len(seg) < n:
        seg = np.pad(seg, ((0, n - len(seg)), (0, 0)))
    return seg


def main():
    from kokoro_onnx import Kokoro
    k = Kokoro(os.path.join(KDIR, "kokoro-v1.0.onnx"), os.path.join(KDIR, "voices-v1.0.bin"))
    os.makedirs(OUT, exist_ok=True)
    for cid, (station, host, _after, text) in CLIPS.items():
        voice, speed, pitch = HOSTS[host]
        wav, sr = k.create(text, voice=voice, speed=speed, lang="hi")
        v = shape(np.asarray(wav, np.float32), sr, pitch)
        v = v / (np.abs(v).max() + 1e-6) * 0.8
        pre, post = int(0.7 * SR), int(1.4 * SR)
        n = pre + len(v) + post
        b = bed(station, n)
        env = np.full(n, 0.14, np.float32)                     # bed under speech
        env[:pre] = np.linspace(0.0, 0.32, pre)                # station sweep in
        env[pre:pre + int(0.25 * SR)] = np.linspace(0.32, 0.14, int(0.25 * SR))
        env[-post:] = np.linspace(0.14, 0.0, post)
        mix = b * env[:, None]
        mix[pre:pre + len(v)] += v[:, None]
        mix = mix / max(1.0, float(np.abs(mix).max()) / 0.95)
        with tempfile.TemporaryDirectory() as td:
            w = os.path.join(td, "m.wav")
            sf.write(w, mix, SR)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "3",
                            os.path.join(OUT, cid + ".ogg")], check=True)
        print(f"{cid}: {n / SR:.1f}s")


if __name__ == "__main__":
    main()
