# NetDiag

Windows batch script that collects network and system diagnostics into a report folder (and ZIP when available).

## Usage

```
netdiag.bat [--no-network] [--no-powershell|--no-ps] [--no-pause]
```

## Options

- `--no-network`: skip external lookups/pings and other network tests.
- `--no-powershell` or `--no-ps`: disable PowerShell fallbacks and run batch/WMIC/built-in commands only.
- `--no-pause`: do not pause at the end.

## Output

- Creates `NetDiag_<COMPUTERNAME>_<timestamp>` on the Desktop; falls back to `%TEMP%` if Desktop is unavailable.
- If `tar` is available, a ZIP is created and the working folder is removed. If not, the folder is left intact.

## Notes

- Some sections require admin privileges (for example, session listing).
- If PowerShell is blocked by policy, use `--no-powershell`.
