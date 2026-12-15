# XRempit YOLO AI Server

Local HTTP API wrapping `my_model.pt` (YOLO26s) to scan incident photos for rempit traffic violations and return annotated bounding-box previews plus `aiViolations` tags.

## Start the AI Server

Double-click or run from `xrempit\`:

```powershell
.\ai_server\start_ai_server.bat
```

By default it listens on `http://127.0.0.1:8000` and loads `ai_server\models\my_model.pt`.

### Custom Model / Port

```powershell
.\ai_server\start_ai_server.bat --port 8000 --model "ai_server\models\my_model.pt"
```

### Pointing Flutter at a Custom URL

By default:
- Web / Desktop / iOS use `http://127.0.0.1:8000`
- Android Emulator uses `http://10.0.2.2:8000`

Override at build/run time with:

```powershell
flutter run -d web-server --web-port 8080 --dart-define=AI_SERVER_URL=http://127.0.0.1:8000
```
