import argparse
import base64
import json
import os
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

import cv2
import numpy as np
from ultralytics import YOLO

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_EXTERNAL_MODEL = Path(
    r"c:\Users\akmal\OneDrive\Documents\yolo\all dataset\my_model\my_model.pt"
)
MAX_IMAGE_BYTES = 15 * 1024 * 1024
MIN_ANNOTATED_DIM = 720
MAX_ANNOTATED_DIM = 960
MAX_DATA_URL_BASE64_LEN = 600_000

VIOLATION_CLASSES = {
    "without-helmet": "No Helmet",
    "wheelie": "Wheelie",
    "superman-stunt": "Superman Stunt",
    "gathering": "Illegal Gathering",
}

BOX_COLORS_BGR = {
    "without-helmet": (45, 45, 225),
    "wheelie": (35, 35, 220),
    "superman-stunt": (25, 25, 210),
    "gathering": (0, 140, 245),
    "motorcycle": (235, 130, 37),
    "rider": (210, 160, 40),
    "with-helmet": (105, 150, 5),
    "license-plate": (140, 175, 40),
    "side-mirror": (160, 185, 60),
}


def resolve_model_path(cli_model: str | None = None) -> Path:
    candidates: list[Path] = []
    if cli_model:
        candidates.append(Path(cli_model))
    env_model = os.environ.get("AI_MODEL_PATH", "").strip()
    if env_model:
        candidates.append(Path(env_model))
    candidates.append(BASE_DIR / "models" / "my_model.pt")
    candidates.append(DEFAULT_EXTERNAL_MODEL)

    for candidate in candidates:
        if candidate.is_file():
            return candidate
    tried = ", ".join(str(p) for p in candidates)
    raise FileNotFoundError(f"Could not find YOLO model. Checked: {tried}")


def extract_violation_tags(detected_classes: set[str]) -> list[str]:
    normalized = {c.strip().lower() for c in detected_classes if c.strip()}
    violations: list[str] = []

    for cls_name, tag in VIOLATION_CLASSES.items():
        if cls_name in normalized and tag not in violations:
            violations.append(tag)

    if "motorcycle" in normalized:
        if "side-mirror" not in normalized:
            violations.append("No Side Mirror")
        if "license-plate" not in normalized:
            violations.append("No License Plate")

    return violations


def decode_image_payload(payload: dict[str, Any]) -> np.ndarray:
    raw_b64 = str(payload.get("imageBase64") or "").strip()
    raw_url = str(payload.get("imageUrl") or "").strip()

    if raw_b64:
        image_bytes = _decode_base64_bytes(raw_b64)
    elif raw_url:
        if raw_url.startswith("data:image/"):
            image_bytes = _decode_base64_bytes(raw_url)
        elif raw_url.startswith("http://") or raw_url.startswith("https://"):
            req = urllib.request.Request(
                raw_url,
                headers={"User-Agent": "XRempit-AI-Server/1.0"},
            )
            with urllib.request.urlopen(req, timeout=15) as resp:
                image_bytes = resp.read(MAX_IMAGE_BYTES + 1)
            if len(image_bytes) > MAX_IMAGE_BYTES:
                raise ValueError("Remote image exceeds 15 MB limit.")
        else:
            raise ValueError("Unsupported imageUrl scheme.")
    else:
        raise ValueError("Provide either 'imageBase64' or 'imageUrl'.")

    if len(image_bytes) > MAX_IMAGE_BYTES:
        raise ValueError("Image exceeds 15 MB limit.")

    arr = np.frombuffer(image_bytes, dtype=np.uint8)
    frame = cv2.imdecode(arr, cv2.IMREAD_COLOR)
    if frame is None:
        raise ValueError("Unable to decode image bytes.")
    return frame


def _decode_base64_bytes(raw: str) -> bytes:
    if ";base64," in raw:
        raw = raw.split(";base64,", 1)[1]
    try:
        return base64.b64decode(raw, validate=True)
    except Exception:
        return base64.b64decode(raw)


def encode_annotated_data_url(frame: np.ndarray) -> str:
    h, w = frame.shape[:2]
    longest = max(h, w)
    resized = frame
    if longest > MAX_ANNOTATED_DIM:
        scale = MAX_ANNOTATED_DIM / float(longest)
        resized = cv2.resize(
            frame,
            (max(1, int(w * scale)), max(1, int(h * scale))),
            interpolation=cv2.INTER_AREA,
        )

    for quality in (80, 65, 50):
        ok, buf = cv2.imencode(
            ".jpg", resized, [int(cv2.IMWRITE_JPEG_QUALITY), quality]
        )
        if not ok:
            continue
        b64 = base64.b64encode(buf.tobytes()).decode("ascii")
        if len(b64) <= MAX_DATA_URL_BASE64_LEN or quality == 50:
            return f"data:image/jpeg;base64,{b64}"

    raise RuntimeError("Failed to encode annotated image as JPEG.")


def _rects_overlap(
    a: tuple[int, int, int, int], b: tuple[int, int, int, int]
) -> bool:
    return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


def analyze_frame(model: YOLO, frame: np.ndarray, conf: float) -> dict[str, Any]:
    results = model.predict(frame, conf=conf, verbose=False)

    h, w = frame.shape[:2]
    longest = max(h, w)
    scale = 1.0
    if longest > MAX_ANNOTATED_DIM:
        scale = MAX_ANNOTATED_DIM / float(longest)
        annotated = cv2.resize(
            frame,
            (max(1, int(round(w * scale))), max(1, int(round(h * scale)))),
            interpolation=cv2.INTER_AREA,
        )
    elif 0 < longest < MIN_ANNOTATED_DIM:
        scale = MIN_ANNOTATED_DIM / float(longest)
        annotated = cv2.resize(
            frame,
            (max(1, int(round(w * scale))), max(1, int(round(h * scale)))),
            interpolation=cv2.INTER_CUBIC,
        )
    else:
        annotated = frame.copy()

    canvas_h, canvas_w = annotated.shape[:2]
    detections: list[dict[str, Any]] = []
    detected_classes: set[str] = set()
    placed_labels: list[tuple[int, int, int, int]] = []

    labels = model.names
    boxes = results[0].boxes if results else None

    if boxes is not None:
        for det in boxes:
            coords = det.xyxy.cpu().numpy().squeeze()
            x1, y1, x2, y2 = [int(v) for v in coords]
            cls_idx = int(det.cls.item())
            cls_name = str(labels[cls_idx])
            score = float(det.conf.item())

            detected_classes.add(cls_name)
            detections.append(
                {
                    "className": cls_name,
                    "confidence": round(score, 4),
                    "box": [x1, y1, x2, y2],
                }
            )

            dx1 = max(0, min(canvas_w - 1, int(round(x1 * scale))))
            dy1 = max(0, min(canvas_h - 1, int(round(y1 * scale))))
            dx2 = max(0, min(canvas_w - 1, int(round(x2 * scale))))
            dy2 = max(0, min(canvas_h - 1, int(round(y2 * scale))))

            color = BOX_COLORS_BGR.get(cls_name.lower(), (59, 130, 246))
            cv2.rectangle(annotated, (dx1, dy1), (dx2, dy2), color, 2, cv2.LINE_AA)
            label_text = f"{cls_name} {int(round(score * 100))}%"
            (tw, th), baseline = cv2.getTextSize(
                label_text, cv2.FONT_HERSHEY_SIMPLEX, 0.6, 2
            )
            label_h = th + baseline + 8
            label_x = max(0, min(dx1, max(0, canvas_w - tw - 8)))
            label_y = max(dy1, th + 10)

            while True:
                lx1 = label_x
                ly1 = label_y - th - 10
                lx2 = min(canvas_w, label_x + tw + 8)
                ly2 = min(canvas_h, label_y + baseline - 2)
                candidate = (lx1, ly1, lx2, ly2)
                if not any(_rects_overlap(candidate, prev) for prev in placed_labels):
                    break
                if ly2 + label_h > canvas_h:
                    break
                label_y += label_h

            lx1 = label_x
            ly1 = max(0, label_y - th - 10)
            lx2 = min(canvas_w, label_x + tw + 8)
            ly2 = min(canvas_h, label_y + baseline - 2)
            placed_labels.append((lx1, ly1, lx2, ly2))

            cv2.rectangle(
                annotated,
                (lx1, ly1),
                (lx2, ly2),
                color,
                cv2.FILLED,
            )
            cv2.putText(
                annotated,
                label_text,
                (lx1 + 4, label_y - 6),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.6,
                (255, 255, 255),
                2,
                cv2.LINE_AA,
            )

    violations = extract_violation_tags(detected_classes)
    annotated_data_url = encode_annotated_data_url(annotated)
    return {
        "violations": violations,
        "detections": detections,
        "annotatedImageDataUrl": annotated_data_url,
    }


def make_handler(model: YOLO, model_path: Path):
    class YoloHandler(BaseHTTPRequestHandler):
        def _send_cors_headers(self) -> None:
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")

        def _send_json(self, status: int, data: dict[str, Any]) -> None:
            body = json.dumps(data).encode("utf-8")
            self.send_response(status)
            self._send_cors_headers()
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_OPTIONS(self) -> None:
            self.send_response(204)
            self._send_cors_headers()
            self.end_headers()

        def do_GET(self) -> None:
            if self.path.rstrip("/") == "/health":
                classes = (
                    list(model.names.values())
                    if isinstance(model.names, dict)
                    else list(model.names)
                )
                self._send_json(
                    200,
                    {
                        "status": "ok",
                        "model": str(model_path),
                        "classes": classes,
                    },
                )
                return
            self._send_json(404, {"error": "Not found"})

        def do_POST(self) -> None:
            if self.path.rstrip("/") != "/analyze":
                self._send_json(404, {"error": "Not found"})
                return

            try:
                content_len = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self._send_json(400, {"error": "Invalid Content-Length header."})
                return

            if content_len <= 0 or content_len > MAX_IMAGE_BYTES * 2:
                self._send_json(400, {"error": "Invalid request body size."})
                return

            try:
                raw_body = self.rfile.read(content_len)
                payload = json.loads(raw_body.decode("utf-8"))
                if not isinstance(payload, dict):
                    raise ValueError("JSON body must be an object.")
                conf = float(payload.get("conf", 0.4))
                conf = min(max(conf, 0.05), 0.95)
                frame = decode_image_payload(payload)
            except Exception as exc:
                self._send_json(400, {"error": str(exc)})
                return

            try:
                result = analyze_frame(model, frame, conf=conf)
                self._send_json(200, result)
            except Exception as exc:
                self._send_json(500, {"error": f"Inference failed: {exc}"})

        def log_message(self, format: str, *args: Any) -> None:
            print(f"[AI-Server] {self.address_string()} - {format % args}")

    return YoloHandler


def main() -> None:
    parser = argparse.ArgumentParser(description="XRempit YOLO Violation Detection Server")
    parser.add_argument(
        "--host",
        default=os.environ.get("AI_HOST", "127.0.0.1"),
        help="Host interface to bind (default: 127.0.0.1)",
    )
    parser.add_argument(
        "--port",
        type=int,
        default=int(os.environ.get("AI_PORT", "8000")),
        help="Port to listen on (default: 8000)",
    )
    parser.add_argument(
        "--model",
        default=None,
        help="Optional path to .pt model file",
    )
    args = parser.parse_args()

    model_path = resolve_model_path(args.model)
    print(f"Loading YOLO model from: {model_path}")
    model = YOLO(str(model_path), task="detect")

    server = ThreadingHTTPServer((args.host, args.port), make_handler(model, model_path))
    print(f"XRempit AI server listening on http://{args.host}:{args.port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down XRempit AI server...")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
