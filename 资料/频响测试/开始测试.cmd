@echo off
powershell -NoProfile -Sta -ExecutionPolicy Bypass -WindowStyle Hidden -Command "& (Get-ChildItem -LiteralPath '%~dp0.' -Filter *.ps1 | Select-Object -First 1).FullName"
