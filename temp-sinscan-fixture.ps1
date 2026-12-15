# VersionTag: TEST
function Test-Exempt {
    try { Get-Item foo } catch { }  # SIN-EXEMPT:P002 -- intentional
}
