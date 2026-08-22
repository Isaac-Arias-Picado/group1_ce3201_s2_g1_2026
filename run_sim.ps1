# run_sim.ps1
$env:PATH = "C:\intelFPGA_lite\20.1\quartus\bin64;C:\intelFPGA_lite\20.1\questa_fse\win64;" + $env:PATH

Set-Location -Path "C:\group1_ce3201_s2_g1_2026\sprint0"

Write-Host "Limpiando simulacion anterior..." -ForegroundColor Cyan
if (Test-Path work) { Remove-Item -Recurse -Force work }

Write-Host "Compilando..." -ForegroundColor Cyan
vlib work
vlog src\parity_checker_behavioral.sv src\parity_checker_structural.sv src\parity_checker_top.sv tests\sv\tb_parity_checker.sv

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR en compilacion." -ForegroundColor Red
    exit 1
}

Write-Host "Ejecutando simulacion..." -ForegroundColor Cyan
vsim -c -do "run -all; exit" work.tb_parity_checker > transcript.log 2>&1

Write-Host "Ejecutando parser..." -ForegroundColor Cyan
python tests\sv\parse_logs.py transcript.log

Write-Host "Proceso completado. Revisa questa_test_summary.log" -ForegroundColor Green