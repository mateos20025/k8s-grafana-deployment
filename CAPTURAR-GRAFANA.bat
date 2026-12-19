@echo off
start "" conhost.exe powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0capturar-grafana.ps1"
