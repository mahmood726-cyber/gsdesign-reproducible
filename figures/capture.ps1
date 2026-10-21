# Figure capture: Microsoft Edge headless screenshots of the REAL gsdesign page (served locally) with the COLCORONA
# monitoring plan entered through the page's own #hash inputs. Usage:
#   powershell -NoProfile -File figures\capture.ps1 <base URL, e.g. http://127.0.0.1:8765/gsdesign/> <output dir>
param([string]$Base, [string]$Out)
$edge = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$profile = Join-Path $Out 'edge-profile'
New-Item -ItemType Directory -Force -Path $Out, $profile | Out-Null
# Figure 1: two-sided alpha 0.05, looks at 25/50/75/100% of information, Lan-DeMets O'Brien-Fleming spending, power 80%
$fig1 = 'alpha=0.05&K=4&timing=0.25%2C%200.5%2C%200.75%2C%201&spend=obf&param=1&sided=2&fut=none&fparam=1&bind=0&power=0.8'
# Figure 2: the one-sided (benefit) version of the same plan, alpha 0.025, with the simulation panel run for the trial's
# planning assumptions on the normal approximation (difference 0.0175, SD 0.2398, N = 6000), 100000 trials per difference
$fig2 = 'alpha=0.025&K=4&timing=0.25%2C%200.5%2C%200.75%2C%201&spend=obf&param=1&sided=1&fut=none&fparam=1&bind=0&power=0.8' +
        '&sd=0.2398&nmax=6000&alts=0%2C%200.013125%2C%200.0175&comb=inverseNormal&ssr=0&cp=0.8&smin=1500&smax=3000&th1=&iter=100000&seed=20261021&sim=1'
foreach ($f in @(@('fig1', $fig1, '1400,1250'), @('fig2', $fig2, '1400,1900'))) {
  $png = Join-Path $Out ($f[0] + '.png')
  & $edge --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=2 --window-size=$($f[2]) `
    --user-data-dir=$profile --virtual-time-budget=60000 --screenshot=$png ($Base + '#' + $f[1]) | Out-Null
  Write-Output ("captured " + $png)
}
