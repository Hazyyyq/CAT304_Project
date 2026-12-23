# XRempit YOLO AI Server

Lightweight HTTP API wrapping your custom trained YOLO model (`my_model.onnx` via `onnxruntime`, or `my_model.pt` via `ultralytics`) to scan incident photos for rempit traffic violations and return annotated bounding-box previews plus `aiViolations` tags.

The Flutter app uses **hybrid mode**: it calls this YOLO server first (your custom model) and automatically falls back to **Google Gemini** if the YOLO server is unreachable.

## Free Cloud Deployment (Render — No Credit Card Required)

The server uses `onnxruntime` (~150 MB RAM, no PyTorch needed), so it fits easily inside Render's free 512 MB tier and actually runs **faster on CPU**.

1. Commit & push `xrempit/ai_server/` (including `models/my_model.onnx`, ~36 MB) to GitHub.
   *(Note: `models/my_model.pt` stays ignored in `.gitignore` and `.dockerignore`.)*
2. Sign in to https://render.com (free, no credit card needed).
3. Click **New + → Web Service** and connect your GitHub repository.
4. Configure:
   - **Root Directory:** `xrempit/ai_server`
   - **Language / Runtime:** `Docker`
   - **Instance Type:** `Free`
5. Click **Create Web Service** and wait for it to finish building. Your endpoint URL will look like:
   `https://<your-service>.onrender.com`
   (Opening it in a browser shows the JSON health check with your loaded classes.)
6. Connect Flutter to your deployed YOLO server by either:
   - Pasting that URL into `kDeployedYoloServerUrl` in `lib/Services/ai_detection_service.dart`, **or**
   - Passing it at run time:
     ```powershell
     flutter run --dart-define=AI_SERVER_URL=https://<your-service>.onrender.com
     ```

*(Free-tier note: Render puts free services to sleep after 15 minutes of inactivity. The first request after sleep takes ~30–60s to wake up; while awake, each scan takes ~1–3s.)*

## Local Development Fallback

Double-click or run from `xrempit\`:

```powershell
.\ai_server\start_ai_server.bat
```

It automatically prefers `ai_server\models\my_model.onnx` when present (fast `onnxruntime`), or you can pass `--model "ai_server\models\my_model.pt"` to run PyTorch/Ultralytics directly.

By default, when `kDeployedYoloServerUrl` and `AI_SERVER_URL` are empty:
- Web / Desktop / iOS use `http://127.0.0.1:8000`
- Android Emulator uses `http://10.0.2.2:8000`
