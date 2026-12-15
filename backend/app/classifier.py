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


@dataclass
class ClassificationOutput:
    taxon_class: str  # "aves" | "mammalia" | "empty" | "unknown"
    is_bird: bool
    top_species: str
    confidence: float
    top3: list[dict]
    bbox_norm: Optional[list[float]]  # [xmin, ymin, width, height] normalized 0..1
    dhash_hex: str


class BirdLLMAnalysis(BaseModel):
    is_bird: bool
    verified_species: str
    plumage_notes: str
    behavior: str
    field_note: str
    seed_tray_low: bool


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

        # Option B: Google AIY Vision Birds V1 (LiteRT 224x224 uint8)
        dhash_hex = compute_dhash_and_thumbnail(img_bytes, thumb_path, None)
        if self.interpreter is not None:
            img = Image.open(io.BytesIO(img_bytes)).convert("RGB").resize((224, 224))
            arr = np.expand_dims(np.asarray(img, dtype=np.uint8), axis=0)
            self.interpreter.set_tensor(self.in_idx, arr)
            self.interpreter.invoke()
            raw = self.interpreter.get_tensor(self.out_idx)[0]
            probs = raw.astype(np.float32) / 255.0
            top3_idx = np.argsort(probs)[-3:][::-1]
            top3 = []
            for idx in top3_idx:
                name = self.labels_by_id.get(int(idx), f"class_{idx}")
                top3.append({"species": name, "confidence": round(float(probs[idx]), 3)})
            top = top3[0]
            is_bg = top["species"].lower() == "background"
            return ClassificationOutput(
                taxon_class="empty" if is_bg else "aves",
                is_bird=not is_bg,
                top_species=top["species"],
                confidence=top["confidence"],
                top3=top3,
                bbox_norm=None,
                dhash_hex=dhash_hex,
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


def analyze_with_llm(img_bytes: bytes, cls_out: ClassificationOutput) -> BirdLLMAnalysis:
    """Optional Gemini 2.5 Flash tie-breaker for plumage, behavior, squirrel guard & seed check."""
    if not GEMINI_API_KEY:
        return BirdLLMAnalysis(
            is_bird=cls_out.is_bird,
            verified_species=cls_out.top_species,
            plumage_notes="Optional LLM enrichment disabled (set GEMINI_API_KEY in .env)",
            behavior="Perching at feeder",
            field_note=f"Identified by Google classifier ({int(cls_out.confidence * 100)}% match).",
            seed_tray_low=False,
        )

    from google import genai
    from google.genai import types

    client = genai.Client(api_key=GEMINI_API_KEY)
    prompt = (
        "You are an ornithologist analyzing a backyard smart bird feeder photo. "
        f"Our fast Google vision classifier returned top-3 candidates: {json.dumps(cls_out.top3)}. "
        "Inspect the photo directly. Verify whether an actual bird is present (reject squirrels, "
        "chipmunks, empty perches, or shadows with is_bird=false). Confirm or correct the common "
        "species name, note sex/plumage if visible, describe behavior, write one crisp fun field-guide "
        "sentence, and check if the visible seed tray looks nearly empty (seed_tray_low)."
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
            temperature=0.2,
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
