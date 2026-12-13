---
title: "PowerShell: objects, pipeline and automation at scale"
topic: "languages/powershell/powershell"
scope: "PowerShell 7 automation: object pipeline, cmdlets, modules, remoting, DSC boundaries, security, testing and performance"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://learn.microsoft.com/en-us/powershell/scripting/overview
  - https://learn.microsoft.com/en-us/powershell/scripting/security/security-features
  - https://learn.microsoft.com/en-us/powershell/scripting/security/remoting/running-remote-commands
  - https://learn.microsoft.com/en-us/powershell/scripting/developer/module/understanding-a-windows-powershell-module
  - https://learn.microsoft.com/en-us/powershell/scripting/dsc/overview/dscforengineers
  - https://pester.dev/docs/quick-start
related:
  - references/languages/families/scripting.md
  - references/platforms/windows/windows.md
  - references/platforms/windows/advanced-windows-integration.md
  - references/engineering/security/application-security.md
---

# PowerShell: objects, pipeline and automation at scale

PowerShell is a scripting language and automation shell built on .NET. The
pipeline carries objects, not text, so a command can filter and transform typed
properties without parsing formatted output. The same language runs on Windows,
Linux and macOS through PowerShell 7 (`pwsh`), while Windows PowerShell 5.1
remains common on older Windows systems. The difference matters: module paths,
remoting transports, available cmdlets and the .NET runtime are not identical.

This page covers application and operations automation: the object pipeline,
advanced functions, modules, remoting, desired-state configuration, error
handling, security boundaries, Pester tests and performance. Shell comparison
belongs in `references/languages/families/scripting.md`; Windows integration is
in `references/platforms/windows/advanced-windows-integration.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are writing a reusable automation module, not a one-off command.
- A pipeline produces formatted text where an object was expected.
- A function needs `begin`/`process`/`end`, pipeline input or strict parameter
  validation.
- Remoting, credentials or delegated permissions are part of the task.
- A script works interactively but fails in CI, a scheduled task or a different
  PowerShell edition.
- You need Pester tests and static analysis before shipping automation.

## The model

### Objects and the pipeline

A PowerShell command emits objects. The pipeline passes those objects to the
next command, which can bind a property to a parameter by name or by value.
Formatting is a display concern and should happen at the end, not in the middle
of a data path.

```powershell
Get-ChildItem -LiteralPath . -File |
    Where-Object { $_.Length -gt 1MB } |
    Sort-Object Length -Descending |
    Select-Object -First 5 Name, Length
```

`$_` is the current pipeline object inside a script block. `$PSItem` is an
alias, but `$_` is conventional. A command that returns formatted strings has
already lost the properties a later command needs.

### Commands and functions

A function is a named script block with parameters. An advanced function adds
`[CmdletBinding()]`, common parameters, pipeline input and lifecycle blocks.
Use approved verbs such as `Get`, `Set`, `New`, `Remove`, `Test` and `Invoke` so
discovery and help behave consistently.

```powershell
function Get-LargeFile {
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $Path,

        [ValidateRange(0, 2147483647)]
        [int] $MinimumBytes = 1MB
    )

    process {
        Get-ChildItem -LiteralPath $Path -File -ErrorAction Stop |
            Where-Object Length -ge $MinimumBytes
    }
}
```

The function above was not executed. `$Path` binds from a pipeline property with
the same name, and `process` runs once for each input object. If the function
only needs to run once, omit `process` and use the function body; a `process`
block that assumes one input is a common source of repeated output.

### Scope, modules and discovery

Script scope is not module scope. A module is a file or assembly with its own
session state, exported commands and optional manifest. The manifest is the
public contract: version, root module, exported functions, required modules and
compatible PowerShell edition.

```text
tool/
  tool.psd1
  tool.psm1
  Public/Get-Thing.ps1
  Private/Convert-Thing.ps1
  Tests/tool.Tests.ps1
```

```powershell
# tool.psm1
$public = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1')
$private = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1')

foreach ($file in @($private + $public)) {
    . $file.FullName
}

Export-ModuleMember -Function $public.BaseName
```

This pattern gives each public function a file, loads private helpers without
exporting them, and makes the export list explicit. A module that dot-sources
whatever it finds can execute an unexpected file; keep the directory contents
under version control and review changes.

```powershell
New-ModuleManifest -Path ./tool.psd1 `
    -RootModule ./tool.psm1 `
    -ModuleVersion '0.1.0' `
    -FunctionsToExport @('Get-Thing')

Import-Module ./tool.psd1 -Force
Get-Command -Module tool
```

`$PSScriptRoot` is the directory of the current script or module file. Do not
use the process working directory to find module assets; a scheduled task, CI
job or caller can start elsewhere.

### Error handling

PowerShell has terminating and non-terminating errors. A cmdlet can write a
non-terminating error and continue; `-ErrorAction Stop` turns it into a
terminating error for the current command. `$ErrorActionPreference = 'Stop'`
changes the default for the scope, but it does not make every .NET exception or
native exit code an exception.

```powershell
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($item.PSIsContainer) {
        throw "Expected a file, got a directory: $Path"
    }
    $item.FullName
}
catch [System.Management.Automation.ItemNotFoundException] {
    Write-Error "Missing path: $Path"
}
finally {
    # Release handles or restore temporary state here.
}
```

For a native executable, `$LASTEXITCODE` carries its exit code. PowerShell does
not throw on a non-zero native exit by default. Check it explicitly:

```powershell
& $Executable @Arguments
if ($LASTEXITCODE -ne 0) {
    throw "$Executable failed with exit code $LASTEXITCODE"
}
```

`throw` creates a terminating error. `Write-Error` writes an error record and,
with `$ErrorActionPreference = 'Stop'`, terminates; without it, the caller may
continue. Choose the behaviour deliberately and test it.

## Working knowledge

### Parameters and pipeline input

Use typed parameters, validation attributes and `[ValidateSet]` for a closed
set. Avoid positional parameters on public commands; they make call sites
fragile. `[Parameter(Mandatory)]` prompts interactively when the value is
missing, which is wrong in CI — use `-NonInteractive` or make the parameter
mandatory at the entry point and fail clearly.

```powershell
function Remove-OldLog {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [ValidateRange(1, 3650)]
        [int] $OlderThanDays
    )

    $cutoff = (Get-Date).AddDays(-$OlderThanDays)
    Get-ChildItem -LiteralPath $Path -File -Filter '*.log' |
        Where-Object LastWriteTime -lt $cutoff |
        ForEach-Object {
            if ($PSCmdlet.ShouldProcess($_.FullName, 'Remove')) {
                Remove-Item -LiteralPath $_.FullName -Force
            }
        }
}
```

`SupportsShouldProcess` adds `-WhatIf` and `-Confirm`. A destructive command
should support at least `-WhatIf`; a command that ignores it is not safe to
automate.

### JSON and external data

`ConvertFrom-Json` returns objects, not a hash table by default in current
PowerShell. Use `-AsHashtable` when the code expects keys with arbitrary names,
and validate the shape before indexing.

```powershell
$config = Get-Content -LiteralPath ./config.json -Raw | ConvertFrom-Json
if (-not $config.service -or -not $config.service.port) {
    throw "config.service.port is required"
}
$port = [int] $config.service.port
```

Do not use `Invoke-Expression` to parse data or build commands. It executes
text. Use the call operator with an argument array, or a typed API.

### Remoting

PowerShell remoting uses WS-Management/WinRM on Windows PowerShell and can use
SSH in PowerShell 7. The transport and authentication decide what identity the
remote command sees. A remote session is not a security boundary by itself;
the remote endpoint's authorization does.

On a Windows WSMan endpoint:

```powershell
$session = New-PSSession -ComputerName server01
try {
    Invoke-Command -Session $session -ScriptBlock {
        Get-Service | Where-Object Status -eq 'Stopped'
    }
}
finally {
    Remove-PSSession -Session $session
}
```

On PowerShell 7, `New-PSSession -HostName` is the SSH path; `-ComputerName`
uses WSMan. Check the target's configured transport instead of assuming one.
Avoid passing credentials in plain text. Use the platform's credential store,
`Get-Credential`, or a secret-management module, and scope the account to the
smallest permission set that works.

### Desired State Configuration

DSC expresses configuration as code and detects drift. Windows PowerShell 5.1
uses the `Configuration` keyword and a Local Configuration Manager; PowerShell 7
uses newer DSC tooling that may be installed separately. The two are not
interchangeable. Verify which DSC version the target manages before copying a
configuration example.

```powershell
# Windows PowerShell 5.1 example; not portable to PowerShell 7 DSC.
Configuration WebServer {
    Node localhost {
        WindowsFeature IIS {
            Ensure = 'Present'
            Name   = 'Web-Server'
        }
    }
}
```

The example is illustrative and was not executed. In production, compile and
apply the configuration through the target's DSC pipeline, store credentials
outside the MOF, and test drift detection. DSC describes desired state; it does
not make an unsafe package or an over-privileged account safe.

## Testing and debugging

Pester is the common test framework. It supports `Describe`, `Context`, `It`,
mocks and assertions. Keep tests beside the module and run them with the same
PowerShell edition as production.

```powershell
# Tests/tool.Tests.ps1
BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../tool.psd1') -Force
}

Describe 'Get-Thing' {
    It 'returns the expected value' {
        Get-Thing -Name 'alpha' | Should -Be 'alpha'
    }

    It 'rejects an empty name' {
        { Get-Thing -Name '' } | Should -Throw
    }
}
```

```powershell
Invoke-Pester -Path ./Tests
Invoke-ScriptAnalyzer -Path ./tool -Recurse
```

Pester's mock can replace a command, but a mock that hides the real boundary
does not prove the real call. Use integration tests for remoting, file system,
registry and external executables. `Invoke-ScriptAnalyzer` catches style and
some security issues; it does not prove business logic.

For debugging, use `Set-PSBreakpoint`, `Wait-Debugger` and the VS Code PowerShell
extension. `Set-PSDebug -Trace 1` is noisy and should be temporary. For a
non-interactive failure, capture `$Error[0]` with `Format-List * -Force` and the
full exception chain, not only the formatted message.

## Security

- **Execution policy is not a security boundary.** It controls script loading on
  Windows; a user can bypass it. Use AppLocker, WDAC, constrained language mode,
  signed scripts and least privilege for real controls.
- Do not pass user input to `Invoke-Expression`, `Add-Type` source strings or a
  command string. Use parameterized commands and argument arrays.
- Treat `ConvertFrom-Json`, XML, CSV and environment variables as untrusted
  input. Validate types, ranges and allowed values before using a path or a
  command argument.
- Do not store plaintext credentials in a script, a `.psd1`, a DSC MOF or a
  pipeline variable. Use the OS secret store or a secret-management module, and
  restrict who can read the automation account.
- A signed script proves the publisher and integrity, not that the script is
  safe. Review the code and the modules it imports.
- Use the least-privileged account. `Run as Administrator` is not a fix for a
  path or permission problem.
- Restrict remoting endpoints. JEA (Just Enough Administration) can limit
  commands, but it must be configured and tested on the server.

## Performance

PowerShell is optimized for administration and glue, not for tight numeric
loops. The pipeline has overhead per object, and `ForEach-Object` invokes a
script block for each item.

- Prefer cmdlets that filter at the source (`Get-ChildItem -Filter`) over
  fetching everything and filtering in PowerShell.
- Avoid `+=` on arrays in a loop; use `System.Collections.Generic.List[T]` or
  let the pipeline stream.
- Use `ForEach-Object -Parallel` in PowerShell 7 for independent, long-running
  work, with a deliberate `-ThrottleLimit`. It creates runspaces; it is not free
  and output ordering is not guaranteed.
- Use .NET methods for hot string or collection work when the operation is
  measurable and the code remains readable.
- Measure with `Measure-Command` and a realistic input. Report the PowerShell
  edition, OS and input size. A single interactive timing is not a benchmark.
- For a native command, the child process dominates; optimizing the PowerShell
  wrapper will not fix a slow executable.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Pipeline emits formatted text and later commands fail | `Format-Table`/`Out-String` used mid-pipeline | Remove formatting until the final display step |
| Script works in the console but fails in CI | Interactive prompt or missing module path | Make parameters mandatory, set `-NonInteractive`, use `$PSScriptRoot` |
| `Get-Item` error does not stop the script | Non-terminating error | Add `-ErrorAction Stop` or set and test the scope preference |
| Native tool fails but script reports success | `$LASTEXITCODE` not checked | Check the exit code after every native call |
| Module command is not found after import | Function not exported or manifest list is wrong | Check `Export-ModuleMember`, `FunctionsToExport` and `Get-Command -Module` |
| Remote command sees the wrong identity | Wrong transport or delegation | Inspect the session, authentication and remote authorization |
| DSC applies an old configuration | Wrong DSC version or stale MOF | Verify the target's DSC tooling, recompile, and test drift |
| Secret appears in transcript or logs | Plaintext credential or verbose argument | Use a secret store; redact logs; disable transcript for sensitive runs |

## Verification

No PowerShell code on this page was executed in this batch. Verify with the
edition the target actually runs:

```powershell
$PSVersionTable
Get-Module -ListAvailable tool
Import-Module ./tool.psd1 -Force
Get-Command -Module tool
Invoke-Pester -Path ./Tests
Invoke-ScriptAnalyzer -Path ./tool -Recurse
```

Run the module from a different working directory to prove `$PSScriptRoot` is
used. Run a destructive command with `-WhatIf` before running it for real. Test
remoting against the configured transport, and test the failure path with a
missing path, an invalid value and a non-zero native exit. A command that
returns no output is not necessarily a success; check `$?` and
`$LASTEXITCODE` as appropriate.

## Sources

- PowerShell overview: <https://learn.microsoft.com/en-us/powershell/scripting/overview>
- PowerShell security features: <https://learn.microsoft.com/en-us/powershell/scripting/security/security-features>
- PowerShell remoting: <https://learn.microsoft.com/en-us/powershell/scripting/security/remoting/running-remote-commands>
- PowerShell modules: <https://learn.microsoft.com/en-us/powershell/scripting/developer/module/understanding-a-windows-powershell-module>
- PowerShell DSC overview: <https://learn.microsoft.com/en-us/powershell/scripting/dsc/overview/dscforengineers>
- Pester quick start: <https://pester.dev/docs/quick-start>

## Related

- `references/languages/families/scripting.md` — Bash, Fish, Zsh, PowerShell and
  the rest of the automation-language comparison.
- `references/platforms/windows/windows.md` — Windows objects, services,
  permissions and the shell model.
- `references/platforms/windows/advanced-windows-integration.md` — native
  Windows integration beyond a PowerShell script.
- `references/engineering/security/application-security.md` — threat modelling,
  authorization and secure defaults for the system the script changes.
