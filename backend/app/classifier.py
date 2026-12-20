from __future__ import annotations

import io
import json
import os
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

import imagehash
import numpy as np
from PIL import Image
from pydantic import BaseModel

CLASSIFIER_BACKEND = os.getenv("CLASSIFIER_BACKEND", "aiy_tflite").lower()
TFLITE_MODEL_PATH = os.getenv("BIRDS_TFLITE_PATH", "./models/birds_v1.tflite")
TFLITE_LABELS_PATH = os.getenv("BIRDS_LABELS_PATH", "./models/birds_v1_labels.csv")
GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")


AUTO_PASS_CONFIDENCE = float(os.getenv("AUTO_PASS_CONFIDENCE", "0.92"))
INTERPOSE_CONFIDENCE = float(os.getenv("MIN_CONFIDENCE", "0.85"))


@dataclass
class ClassificationOutput:
    taxon_class: str  # "aves" | "mammalia" | "empty" | "unknown"
    is_bird: bool
    top_species: str
    confidence: float
    top3: list[dict]
    bbox_norm: Optional[list[float]]  # [xmin, ymin, width, height] normalized 0..1
    dhash_hex: str
    background_prob: float = 0.0
    top1_margin: float = 1.0
    multi_crop_agreement: bool = True
    suspected_non_bird: bool = False
    non_bird_reason: str = ""


class BirdLLMAnalysis(BaseModel):
    is_bird: bool
    verified_species: str
    plumage_notes: str
    behavior: str
    field_note: str
    seed_tray_low: bool
    verified_confidence: float = 0.0
    species_definition: str = ""
    rejection_reason: str = ""


class BirdAudioCandidate(BaseModel):
    species: str
    confidence: float


class BirdAudioAnalysis(BaseModel):
    is_bird_sound: bool
    species: str
    confidence: float
    vocalization_type: str
    field_note: str
    top3: list[BirdAudioCandidate]


def _center_square_crop(img: Image.Image, scale: float = 1.0) -> Image.Image:
    """Aspect-preserving center square crop (optionally zoomed to inner perch ROI)."""
    w, h = img.size
    side = max(16, int(min(w, h) * scale))
    left = max(0, (w - side) // 2)
    top = max(0, (h - side) // 2)
    return img.crop((left, top, left + side, top + side))


def estimate_human_skin_ratio(img: Image.Image) -> float:
    """Estimates fraction of center frame matching warm human skin tones in YCbCr space.
    Used only as a soft interposing signal when confidence is below 92% — never vetoes sharp high-confidence birds."""
    center = _center_square_crop(img, scale=0.72).resize((96, 96)).convert("YCbCr")
    arr = np.asarray(center, dtype=np.uint8)
    y = arr[:, :, 0]
    cb = arr[:, :, 1]
    cr = arr[:, :, 2]
    skin_mask = (y >= 65) & (cb >= 82) & (cb <= 124) & (cr >= 138) & (cr <= 173)
    return float(np.mean(skin_mask))


def evaluate_bird_decision(
    cls_out: ClassificationOutput,
    llm: BirdLLMAnalysis,
    min_conf: float = INTERPOSE_CONFIDENCE,
    auto_pass_conf: float = AUTO_PASS_CONFIDENCE,
) -> dict:
    """3-tier classification decision gate:
    - Tier 1 (>= 92%): Auto-pass bird classification unless explicitly vetoed as non-bird.
    - Tier 2 (85%..92% or < 85%): Interposing definition/verification check (Gemini or TTA/margin/non-bird guard).
    - Tier 3 (< 85% or non-bird): Cleanly rejected with a user-friendly summary readout.
    """
    gate_pct = int(round(min_conf * 100))
    effective_conf = float(cls_out.confidence)
    gemini_verified = bool(llm.is_bird and llm.verified_confidence > 0.0)
    if gemini_verified:
        effective_conf = max(effective_conf, float(llm.verified_confidence))

    species = (llm.verified_species or cls_out.top_species or "Unknown Bird").strip()
    conf_pct = int(round(effective_conf * 100))
    interposed = cls_out.confidence < auto_pass_conf or cls_out.suspected_non_bird

    # Hard non-bird rejection (empty perch, mammal, human face/hand, or Gemini veto)
    if cls_out.taxon_class == "empty" or not llm.is_bird:
        reason = (llm.rejection_reason or cls_out.non_bird_reason or "No bird detected in frame").strip()
        return {
            "accepted": False,
            "status": "rejected_non_bird",
            "species": species,
            "confidence": round(effective_conf, 3),
            "interposed": interposed,
            "summary": f"No bird confirmed — filtered out ({reason}).",
        }

    # Tier 1: High-confidence >= 92% bird classification passes immediately
    if effective_conf >= auto_pass_conf and not (cls_out.suspected_non_bird and not gemini_verified):
        return {
            "accepted": True,
            "status": "ok",
            "species": species,
            "confidence": round(effective_conf, 3),
            "interposed": False,
            "summary": f"{species} ({conf_pct}% match) — Added to your Feed.",
        }

    # Tier 2: Interposing guard when offline (no Gemini verification) and non-bird heuristic triggered
    if cls_out.suspected_non_bird and not gemini_verified:
        reason = cls_out.non_bird_reason or "Subject did not pass bird verification"
        return {
            "accepted": False,
            "status": "rejected_non_bird",
            "species": species,
            "confidence": round(effective_conf, 3),
            "interposed": True,
            "summary": f"No bird confirmed — filtered out ({reason}).",
        }

    # Tier 3: Below 85% confidence threshold after interposing check
    if effective_conf < min_conf:
        return {
            "accepted": False,
            "status": "rejected_low_confidence",
            "species": species,
            "confidence": round(effective_conf, 3),
            "interposed": True,
            "summary": f"Filtered out — top guess {species} ({conf_pct}%) is below the {gate_pct}% gate.",
        }

    # Verified between 85% and 92%
    defn = f" {llm.species_definition.strip()}" if llm.species_definition.strip() else ""
    return {
        "accepted": True,
        "status": "ok",
        "species": species,
        "confidence": round(effective_conf, 3),
        "interposed": True,
        "summary": f"{species} ({conf_pct}% verified match) — Added to your Feed.{defn}",
    }


def compute_dhash_and_thumbnail(
    img_bytes: bytes, thumb_out_path: Path, bbox_norm: Optional[list[float]] = None
) -> str:
    """Generates a cropped 480px notification thumbnail and returns a 64-bit dHash."""
    img = Image.open(io.BytesIO(img_bytes)).convert("RGB")
    w, h = img.size

    if bbox_norm and len(bbox_norm) == 4:
        bx, by, bw, bh = bbox_norm
        pad_x, pad_y = bw * 0.12, bh * 0.12
        x0 = max(0, int((bx - pad_x) * w))
        y0 = max(0, int((by - pad_y) * h))
        x1 = min(w, int((bx + bw + pad_x) * w))
        y1 = min(h, int((by + bh + pad_y) * h))
        if (x1 - x0) > 40 and (y1 - y0) > 40:
            crop = img.crop((x0, y0, x1, y1))
        else:
            crop = img
    else:
        crop = img

    dhash_hex = str(imagehash.dhash(crop, hash_size=8))
    thumb = crop.copy()
    thumb.thumbnail((480, 480))
    thumb.save(thumb_out_path, format="JPEG", quality=85)
    return dhash_hex


def hamming_distance_hex(h1: Optional[str], h2: Optional[str]) -> int:
    if not h1 or not h2 or len(h1) != len(h2):
        return 64
    return bin(int(h1, 16) ^ int(h2, 16)).count("1")


COMMON_BIRD_NAMES: dict[str, str] = {
    "Cardinalis cardinalis": "Northern Cardinal",
    "Cardinalis sinuatus": "Pyrrhuloxia",
    "Cyanocitta cristata": "Blue Jay",
    "Cyanocitta stelleri": "Steller's Jay",
    "Poecile atricapillus": "Black-capped Chickadee",
    "Poecile carolinensis": "Carolina Chickadee",
    "Baeolophus bicolor": "Tufted Titmouse",
    "Spinus tristis": "American Goldfinch",
    "Spinus psaltria": "Lesser Goldfinch",
    "Turdus migratorius": "American Robin",
    "Thryothorus ludovicianus": "Carolina Wren",
    "Zenaida macroura": "Mourning Dove",
    "Melospiza melodia": "Song Sparrow",
    "Zonotrichia albicollis": "White-throated Sparrow",
    "Agelaius phoeniceus": "Red-winged Blackbird",
    "Sialia sialis": "Eastern Bluebird",
    "Haemorhous mexicanus": "House Finch",
    "Haemorhous purpureus": "Purple Finch",
    "Dryobates pubescens": "Downy Woodpecker",
    "Leuconotopicus villosus": "Hairy Woodpecker",
    "Melanerpes carolinus": "Red-bellied Woodpecker",
    "Sitta carolinensis": "White-breasted Nuthatch",
    "Junco hyemalis": "Dark-eyed Junco",
    "Passerina cyanea": "Indigo Bunting",
    "Archilochus colubris": "Ruby-throated Hummingbird",
    "Mimus polyglottos": "Northern Mockingbird",
    "Dumetella carolinensis": "Gray Catbird",
    "Toxostoma rufum": "Brown Thrasher",
    "Strix varia": "Barred Owl",
}


class GoogleBirdClassifier:
    """Two-backend Tier-2 Google Vision Classifier:
    - 'speciesnet': Google SpeciesNet v4.0.1a (MegaDetector v5a + 2,000+ species + regional geofence)
    - 'aiy_tflite': Google AIY Vision Birds V1 (224x224 uint8 MobileNetV2 via LiteRT)
    """

    def __init__(self) -> None:
        self.labels_by_id: dict[int, str] = {}
        self.interpreter = None
        self.speciesnet = None
        self.in_idx = 0
        self.out_idx = 0

        if CLASSIFIER_BACKEND == "speciesnet":
            try:
                from speciesnet import SpeciesNet

                self.speciesnet = SpeciesNet("kaggle:google/speciesnet/pyTorch/v4.0.1a")
            except Exception as exc:
                print(f"[ML] SpeciesNet unavailable ({exc}); falling back to LiteRT/stub.")

        if self.speciesnet is None and Path(TFLITE_MODEL_PATH).exists():
            try:
                from ai_edge_litert.interpreter import Interpreter

                self.interpreter = Interpreter(model_path=TFLITE_MODEL_PATH)
                self.interpreter.allocate_tensors()
                self.in_idx = self.interpreter.get_input_details()[0]["index"]
                self.out_idx = self.interpreter.get_output_details()[0]["index"]
                if Path(TFLITE_LABELS_PATH).exists():
                    # IMPORTANT: Index strictly by explicit CSV `id` column (line 2 is `964,background`!)
                    # Appending sequentially shifts every species ID by +1 and causes wrong IDs!
                    with open(TFLITE_LABELS_PATH, "r", encoding="utf-8") as f:
                        for line in f.read().splitlines()[1:]:
                            parts = line.split(",", 1)
                            if len(parts) == 2 and parts[0].strip().isdigit():
                                class_id = int(parts[0].strip())
                                sci_name = parts[1].strip()
                                self.labels_by_id[class_id] = COMMON_BIRD_NAMES.get(sci_name, sci_name)
            except Exception as exc:
                print(f"[ML] LiteRT load error ({exc}); running in graceful stub mode.")

    def predict(
        self,
        img_bytes: bytes,
        img_path: Path,
        thumb_path: Path,
        country: str = "USA",
        admin1: str = "NC",
    ) -> ClassificationOutput:
        # Option A: Google SpeciesNet (MegaDetector + Regional Geofencing + Mammal Rejection)
        if self.speciesnet is not None:
            res = self.speciesnet.predict(
                instances_dict={
                    "instances": [
                        {"filepath": str(img_path), "country": country, "admin1_region": admin1}
                    ]
                }
            )
            pred = res.get("predictions", [{}])[0]
            detections = pred.get("detections", [])
            animal_dets = [d for d in detections if d.get("category") == "1" and d.get("conf", 0) >= 0.25]
            bbox = animal_dets[0].get("bbox") if animal_dets else None
            dhash_hex = compute_dhash_and_thumbnail(img_bytes, thumb_path, bbox)

            if not animal_dets:
                return ClassificationOutput(
                    taxon_class="empty",
                    is_bird=False,
                    top_species="Empty Perch",
                    confidence=0.0,
                    top3=[],
                    bbox_norm=None,
                    dhash_hex=dhash_hex,
                )

            cls_block = pred.get("classifications", {})
            raw_classes = cls_block.get("classes", [])[:3]
            raw_scores = cls_block.get("scores", [])[:3]
            top3 = []
            taxon_class = "unknown"
            for i, (tax_str, score) in enumerate(zip(raw_classes, raw_scores)):
                tokens = tax_str.split(";")
                common = tokens[-1].strip().title() if tokens else tax_str
                if i == 0 and len(tokens) > 1:
                    taxon_class = tokens[1].strip().lower()
                top3.append({"species": common, "confidence": round(float(score), 3), "taxonomy": tax_str})

            top = top3[0] if top3 else {"species": "Unidentified", "confidence": 0.0}
            return ClassificationOutput(
                taxon_class=taxon_class,
                is_bird=(taxon_class == "aves"),
                top_species=top["species"],
                confidence=top["confidence"],
                top3=top3,
                bbox_norm=bbox,
                dhash_hex=dhash_hex,
            )

        # Option B: Google AIY Vision Birds V1 (LiteRT 224x224 uint8 with 3-Crop TTA & Non-Bird Guard)
        dhash_hex = compute_dhash_and_thumbnail(img_bytes, thumb_path, None)
        if self.interpreter is not None:
            full_img = Image.open(io.BytesIO(img_bytes)).convert("RGB")
            crops = [
                _center_square_crop(full_img, scale=1.0).resize((224, 224)),
                _center_square_crop(full_img, scale=0.72).resize((224, 224)),
                _center_square_crop(full_img, scale=1.0).transpose(Image.FLIP_LEFT_RIGHT).resize((224, 224)),
            ]
            prob_stack = []
            crop_top_ids = []
            for crop in crops:
                arr = np.expand_dims(np.asarray(crop, dtype=np.uint8), axis=0)
                self.interpreter.set_tensor(self.in_idx, arr)
                self.interpreter.invoke()
                raw = self.interpreter.get_tensor(self.out_idx)[0]
                p = raw.astype(np.float32) / 255.0
                prob_stack.append(p)
                crop_top_ids.append(int(np.argmax(p)))

            probs = np.mean(prob_stack, axis=0)
            top3_idx = np.argsort(probs)[-3:][::-1]
            top3 = []
            for idx in top3_idx:
                name = self.labels_by_id.get(int(idx), f"class_{idx}")
                top3.append({"species": name, "confidence": round(float(probs[idx]), 3)})
            top = top3[0]
            top1_prob = float(probs[top3_idx[0]])
            top2_prob = float(probs[top3_idx[1]]) if len(top3_idx) > 1 else 0.0
            top1_margin = max(0.0, top1_prob - top2_prob)
            bg_prob = float(probs[964]) if len(probs) > 964 else 0.0
            multi_crop_agreement = crop_top_ids[0] == crop_top_ids[1]

            is_bg = top["species"].lower() == "background"
            skin_ratio = estimate_human_skin_ratio(full_img)

            suspected_non_bird = False
            non_bird_reason = ""
            if is_bg or bg_prob >= 0.18:
                suspected_non_bird = True
                non_bird_reason = "mostly background or non-bird scene"
            elif skin_ratio >= 0.24 and (top1_prob < AUTO_PASS_CONFIDENCE or top1_margin < 0.35):
                suspected_non_bird = True
                non_bird_reason = "possible person or hand in frame"
            elif not multi_crop_agreement and top1_prob < INTERPOSE_CONFIDENCE:
                suspected_non_bird = True
                non_bird_reason = "inconsistent framing across crops"
            elif top1_margin < 0.15 and top1_prob < AUTO_PASS_CONFIDENCE:
                suspected_non_bird = True
                non_bird_reason = "ambiguous species match"

            return ClassificationOutput(
                taxon_class="empty" if is_bg else "aves",
                is_bird=not is_bg,
                top_species=top["species"],
                confidence=top["confidence"],
                top3=top3,
                bbox_norm=None,
                dhash_hex=dhash_hex,
                background_prob=round(bg_prob, 3),
                top1_margin=round(top1_margin, 3),
                multi_crop_agreement=multi_crop_agreement,
                suspected_non_bird=suspected_non_bird,
                non_bird_reason=non_bird_reason,
            )

        # Graceful bench fallback before model weights are downloaded
        return ClassificationOutput(
            taxon_class="aves",
            is_bird=True,
            top_species="Unclassified (model weights not loaded)",
            confidence=0.50,
            top3=[{"species": "Unclassified (model weights not loaded)", "confidence": 0.50}],
            bbox_norm=None,
            dhash_hex=dhash_hex,
        )


def analyze_with_llm(
    img_bytes: bytes,
    cls_out: ClassificationOutput,
    require_interpose: bool = False,
) -> BirdLLMAnalysis:
    """Gemini 2.5 Flash interposing bird-vs-non-bird verifier, species definition & field-note enricher."""
    if not GEMINI_API_KEY:
        is_confirmed_bird = cls_out.is_bird and not cls_out.suspected_non_bird
        return BirdLLMAnalysis(
            is_bird=is_confirmed_bird,
            verified_species=cls_out.top_species,
            plumage_notes="Visual plumage verification available when cloud vision enrichment is active.",
            behavior="Perching at feeder",
            field_note=f"Identified by AvianLens vision classifier ({int(cls_out.confidence * 100)}% match).",
            seed_tray_low=False,
            verified_confidence=0.0,
            species_definition="",
            rejection_reason=cls_out.non_bird_reason if not is_confirmed_bird else "",
        )

    from google import genai
    from google.genai import types

    client = genai.Client(api_key=GEMINI_API_KEY)
    interpose_note = (
        "This capture fell below the 92% fast-pass bar or triggered a non-bird check. "
        "Perform a strict bird-vs-non-bird audit before confirming any species. "
        if require_interpose
        else ""
    )
    prompt = (
        "You are an expert ornithologist verifying a smart bird feeder photo. "
        + interpose_note
        + f"Our fast vision classifier returned top-3 candidates: {json.dumps(cls_out.top3)}. "
        "Inspect the photo directly. CRITICAL: If the subject is a human (face, person, hand), "
        "pet, squirrel, chipmunk, indoor room/desk, empty perch, or blurry non-bird object, "
        "you MUST set is_bird=false and explain briefly in rejection_reason. "
        "Only if a real wild bird is clearly visible, set is_bird=true, confirm or correct the "
        "common species name (verified_species), provide verified_confidence (0.0 to 1.0), write a "
        "crisp 1-sentence ornithological species_definition (identifying field marks), note plumage "
        "and behavior, write one fun field_note sentence, and check if the seed tray looks empty (seed_tray_low)."
    )

    resp = client.models.generate_content(
        model="gemini-2.5-flash",
        contents=[
            types.Part.from_bytes(data=img_bytes, mime_type="image/jpeg"),
            prompt,
        ],
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            response_schema=BirdLLMAnalysis,
            temperature=0.15,
        ),
    )
    return BirdLLMAnalysis.model_validate_json(resp.text)


def analyze_bird_audio_with_llm(
    audio_bytes: bytes,
    mime_type: str = "audio/mp4",
    hint_species: str = "",
    region_hint: str = "USA / NC",
) -> BirdAudioAnalysis:
    """Identifies bird songs/calls using Gemini 2.5 Flash native audio understanding."""
    if not GEMINI_API_KEY:
        fallback_sp = hint_species.strip() or "Unidentified Songbird"
        return BirdAudioAnalysis(
            is_bird_sound=True,
            species=fallback_sp,
            confidence=0.86 if hint_species.strip() else 0.50,
            vocalization_type="Song / Call (On-Device Capture)",
            field_note="Recorded on the go. Add GEMINI_API_KEY on your hub for cloud acoustic species verification.",
            top3=[BirdAudioCandidate(species=fallback_sp, confidence=0.86 if hint_species.strip() else 0.50)],
        )

    from google import genai
    from google.genai import types

    client = genai.Client(api_key=GEMINI_API_KEY)
    prompt = (
        "You are an expert field ornithologist specializing in bird bioacoustics. "
        f"Region context: {region_hint}. "
        + (f"On-device acoustic detector hint: {hint_species}. " if hint_species else "")
        + "Listen carefully to this field recording. Determine whether a wild bird song or call is present "
        "(is_bird_sound), identify the most likely bird common species name, estimate confidence (0.0 to 1.0), "
        "provide the top 3 species candidates, note the vocalization_type (e.g. territorial song, alarm call, flight call), "
        "and write one concise, engaging field_note describing the acoustic signature."
    )

    resp = client.models.generate_content(
        model="gemini-2.5-flash",
        contents=[
            types.Part.from_bytes(data=audio_bytes, mime_type=mime_type),
            prompt,
        ],
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            response_schema=BirdAudioAnalysis,
            temperature=0.2,
        ),
    )
    return BirdAudioAnalysis.model_validate_json(resp.text)
