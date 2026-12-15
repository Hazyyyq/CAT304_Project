@echo off
set "VENV_PYTHON=C:\Users\akmal\.gemini\antigravity\brain\afc2ff94-1c5b-4d43-94c7-cc2faf948084\scratch\.venv\Scripts\python.exe"
if exist "%VENV_PYTHON%" (
    "%VENV_PYTHON%" "%~dp0server.py" %*
) else (
    python "%~dp0server.py" %*
)
