#!/usr/bin/env python3
"""안내 음성을 만든다. 앱이 소리 내어 읽는 문장을 모두 뽑아 문장마다 mp3 하나로 만든다.

    <MeloTTS를 설치한 파이썬> Config/gen_voice.py android/core/src/main/resources/data Station/Voice Config/voice_index.tsv

    --force         이미 있는 파일도 다시 만든다
    --only <글자>   그 글자가 든 문장만 만든다 (발음을 고친 뒤 몇 개만 다시 만들 때)

MeloTTS(https://github.com/myshell-ai/MeloTTS, MIT)와 ffmpeg가 필요하다. 모델이 수백 MB라 앱에 넣어
그때그때 읽게 할 수는 없어서, 나올 수 있는 문장을 미리 다 만들어 둔다.

문장을 조각내 이어 붙이면 조사가 앞말에 붙어 소리 나는 자리("강남역이에요")가 끊겨 들린다.
그래서 한 파일은 언제나 온전한 문장 하나이고, 앱은 문장 사이에서만 파일을 바꾼다.

파일 이름은 문장의 SHA-256 앞 16자리다(`TripAnnouncement.clipName`). 한글 파일 이름은 파일 시스템마다
자모를 풀어 쓰는 방식이 달라 두 플랫폼에서 같은 이름으로 찾는다는 보장이 없다.
어느 파일이 어느 문장인지는 voice_index.tsv에 적는다.

문장을 만드는 규칙은 두 앱의 `TripTracker`와 같아야 한다. 노선 자료가 바뀌어 새 문장이 생기면
두 앱의 테스트(`testEverySpokenSentenceHasAClip`, `everySpokenSentenceHasAClip`)가 빠진 파일을 알려 준다.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import unicodedata

# 고정 문장. 파일 이름이 `TripAnnouncement.Clip`의 이름과 같다.
TITLES = {
    "soon_exit": "곧 내리실 역입니다.",
    "soon_transfer": "곧 환승역입니다.",
    "next_exit": "다음 역에서 내리세요.",
    "next_transfer": "다음 역에서 환승하세요.",
    "now_exit": "이번 역에서 내리세요.",
    "now_transfer": "이번 역에서 환승하세요.",
}

COUNTS = ["한", "두", "세"]

# 숫자와 기호는 읽는 법을 정해 준다. 맡겨 두면 "3번 문"을 "세 번 문"으로 읽는다.
SINO = ["영", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구", "십"]
ORDINAL = ["", "첫", "두", "세", "네", "다섯", "여섯", "일곱", "여덟", "아홉", "열"]
SPOKEN_NAMES = {
    "4.19민주묘지": "사일구민주묘지",
    "신촌(경의중앙)": "신촌",
    "양평(경의중앙)": "양평",
    "GTX-A": "지티엑스 에이",
}


def clip_name(sentence):
    """`TripAnnouncement.clipName`과 같은 규칙."""
    text = unicodedata.normalize("NFC", sentence)
    return "v" + hashlib.sha256(text.encode("utf-8")).hexdigest()[:16]


def spoken(text):
    """문장을 읽는 엔진에 넘길 글로 바꾼다."""
    for written, said in SPOKEN_NAMES.items():
        text = text.replace(written, said)
    text = re.sub(r"(\d+)번째", lambda m: ORDINAL[int(m.group(1))] + " 번째", text)
    text = re.sub(r"\d", lambda m: SINO[int(m.group(0))], text)
    return text


def station(name):
    return name if name.endswith("역") else name + "역"


def labels(route):
    """`SubwayLine.label`이 돌려줄 수 있는 방면 이름."""
    stations = route["stations"]
    if route["isLoop"]:
        return ["내선순환", "외선순환"]
    found = [stations[-1] + " 방면"]
    if not route["oneWay"]:
        found.append(stations[0] + " 방면")
    else:
        # 두 번 나오는 역 바로 뒤에 한 번만 나오는 역이 오는 첫 자리가 순환 구간의 입구다.
        for i in range(len(stations) - 1):
            if stations.count(stations[i]) == 2 and stations.count(stations[i + 1]) == 1:
                found.append(stations[i] + "순환 방면")
                break
    return found


def describe(door):
    """`FastTransfer.describe`와 같은 규칙."""
    parts = door.split("-")
    return f"{parts[0]}번째 칸 {parts[1]}번 문" if len(parts) == 2 else door


def sentences(data):
    """파일 이름 → 문장. 앱이 읽을 수 있는 문장 전부."""
    lines = json.load(open(os.path.join(data, "lines.json"), encoding="utf-8"))
    doors = json.load(open(os.path.join(data, "fast_transfer.json"), encoding="utf-8"))
    found = dict(TITLES)

    def add(sentence):
        found[clip_name(sentence)] = sentence

    for count in COUNTS:
        add(f"{count} 정거장 남았어요.")
    for route in lines:
        for name in route["stations"]:
            add(f"{station(name)}이에요.")
        for label in labels(route):
            add(f"{route['line']} {label} 열차를 타 주세요.")
    for row in doors:
        add(f"빠른 환승은 {describe(row[-1])}이에요.")
    return found


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("data")
    parser.add_argument("out")
    parser.add_argument("index")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--only")
    args = parser.parse_args()

    found = sentences(args.data)
    os.makedirs(args.out, exist_ok=True)
    with open(args.index, "w", encoding="utf-8") as index:
        index.write("파일\t문장\t읽는 글\n")
        for name, sentence in sorted(found.items(), key=lambda item: item[1]):
            index.write(f"{name}.mp3\t{sentence}\t{spoken(sentence)}\n")

    # 자료가 바뀌어 더는 쓰지 않는 파일을 알려 준다. 지우는 것은 사람이 한다.
    stale = sorted(f for f in os.listdir(args.out) if f.endswith(".mp3") and f[:-4] not in found)
    if stale:
        print(f"쓰지 않는 파일 {len(stale)}개: {' '.join(stale)}", file=sys.stderr)

    todo = [(name, sentence) for name, sentence in sorted(found.items())
            if (args.force or not os.path.exists(os.path.join(args.out, name + ".mp3")))
            and (args.only is None or args.only in sentence)]
    print(f"문장 {len(found)}개 중 {len(todo)}개를 만든다")
    if not todo:
        return

    import torch
    from melo.api import TTS

    model = TTS(language="KR", device="cpu")
    speaker = model.hps.data.spk2id["KR"]
    # 음높이를 5% 올려 밝게 하고, 그만큼 빨라진 말을 조금 늦춘다. 앞뒤 무음을 자르고 음량을 맞춘 뒤,
    # 이어 틀 때 문장이 붙어 들리지 않도록 끝에 짧은 쉼을 둔다.
    trim = "silenceremove=start_periods=1:start_threshold=-45dB"
    chain = (f"asetrate=44100*1.05,aresample=44100,atempo=0.98,{trim},areverse,{trim},areverse,"
             "afade=t=in:d=0.01,loudnorm=I=-16:TP=-1.5,apad=pad_dur=0.15")
    with tempfile.TemporaryDirectory() as work:
        wav = os.path.join(work, "clip.wav")
        for done, (name, sentence) in enumerate(todo, 1):
            # 같은 문장은 언제 만들어도 같은 소리가 나게 한다.
            torch.manual_seed(7)
            model.tts_to_file(spoken(sentence), speaker, wav, sdp_ratio=0.6, noise_scale=0.75,
                              noise_scale_w=0.9, speed=1.0, quiet=True)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-af", chain, "-ac", "1",
                            "-ar", "44100", "-b:a", "64k", os.path.join(args.out, name + ".mp3")], check=True)
            if done % 50 == 0 or done == len(todo):
                print(f"{done}/{len(todo)}", flush=True)


if __name__ == "__main__":
    main()
