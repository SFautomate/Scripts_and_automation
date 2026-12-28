#Requires -Version 5.1
#Requires -PSEdition Desktop

# ================================================================
#   @CoNNeC SFautomate @CoNNeC  -  Windows debloat Tool   v1.0
#   Main script. The target lists live in SFautomate.config.psd1.
# ================================================================

<#
.SYNOPSIS
    Removes selected apps for the current user and disables selected
    Windows services and optional features on Windows 11.

.DESCRIPTION
    Every module works in five stages:
    detect -> evaluate -> remove/disable -> verify -> summarise.

    Applications : current user only.
    Services     : system-wide, needs an elevated PowerShell window.
    Features     : system-wide, needs an elevated PowerShell window.

    The script never elevates itself and never restarts Windows.
    It has no automatic rollback; previous states are written to the log.

.PARAMETER Module
    All (default), Applications, Services or Features.

.PARAMETER WhatIf
    Dry-run. Shows and logs what would happen without changing anything.

.EXAMPLE
    .\SFautomate.ps1 -WhatIf

.EXAMPLE
    .\SFautomate.ps1 -Module Applications

.NOTES
    Exit codes: 0 = no failures
                1 = at least one item failed
                2 = stopped early (unsupported system, bad config, no log...)
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('All', 'Applications', 'Services', 'Features')]
    [string]$Module = 'All'
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'


# ================================================================
#   SECTION 1 - Run state
# ================================================================

$Script:ToolVersion  = '1.0'
$Script:IsDryRun     = [bool]$WhatIfPreference
$Script:StartTime    = Get-Date
$Script:IdentityName = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$Script:LogPath      = Join-Path $PSScriptRoot ('SFautomate_{0:yyyyMMdd_HHmmss}_{1}.csv' -f $Script:StartTime, $PID)
$Script:Results      = New-Object 'System.Collections.Generic.List[object]'
$Script:CurrentStep  = 0
$Script:TotalSteps   = 0


# ================================================================
#   SECTION 2 - Console presentation
# ================================================================

function Write-Status {
    # Coloured console line. Presentation only, never used as a log.
    param(
        [ValidateSet('INFO', 'SUCCESS', 'SKIPPED', 'WARNING', 'FAILED', 'NEUTRAL')]
        [string]$Level,
        [string]$Message
    )

    $colours = @{
        INFO    = 'Cyan'
        SUCCESS = 'Green'
        SKIPPED = 'Yellow'
        WARNING = 'Yellow'
        FAILED  = 'Red'
        NEUTRAL = 'White'
    }

    if ($Level -eq 'NEUTRAL') {
        Write-Host "   $Message" -ForegroundColor $colours[$Level]
    }
    else {
        Write-Host ("   [{0,-7}] {1}" -f $Level, $Message) -ForegroundColor $colours[$Level]
    }
}

function Format-BannerLine {
    # Puts text inside the "#@ ... @#" frame, centred or right-aligned.
    param(
        [string]$Text = '',
        [switch]$AlignRight
    )

    $innerWidth = 57
    if ($AlignRight) {
        $content = ($Text + '  ').PadLeft($innerWidth)
    }
    else {
        $leftPadding = [int][Math]::Floor(($innerWidth - $Text.Length) / 2)
        $content = ((' ' * $leftPadding) + $Text).PadRight($innerWidth)
    }
    return '   #@' + $content + '@#'
}

function Write-Banner {
    # Draws one framed banner in one colour.
    param(
        [string[]]$Lines,
        [string]$Colour
    )

    $border  = '  ==============================================================='
    $pattern = '   ' + ('*#' * 30) + '*'

    Write-Host ''
    Write-Host $border -ForegroundColor $Colour
    Write-Host $pattern -ForegroundColor $Colour
    Write-Host (Format-BannerLine) -ForegroundColor $Colour
    foreach ($line in $Lines) {
        Write-Host (Format-BannerLine -Text $line) -ForegroundColor $Colour
    }
    Write-Host (Format-BannerLine -Text "v$Script:ToolVersion" -AlignRight) -ForegroundColor $Colour
    Write-Host $pattern -ForegroundColor $Colour
    Write-Host $border -ForegroundColor $Colour
    Write-Host ''
}

function Show-StartBanner {
    # Flashes three times: color 0B (cyan), 0A (green), 0B (cyan).
    $lines = @('@CoNNeC   S F A U T O M A T E   @CoNNeC', '---- Windows debloat Tool ----')

    foreach ($colour in @('Cyan', 'Green', 'Cyan')) {
        try {
            $Host.UI.RawUI.BackgroundColor = 'Black'
            Clear-Host
        }
        catch {
            # Redirected or remote consoles cannot be cleared. Cosmetic only.
            Write-Verbose "Console could not be cleared: $($_.Exception.Message)"
        }
        Write-Banner -Lines $lines -Colour $colour
        Start-Sleep -Milliseconds 400
    }
}

function Show-GoodbyeBanner {
    Write-Banner -Lines @('@CoNNeC   S F A U T O M A T E   @CoNNeC', '---- Finished. Goodbye! ----') -Colour 'Cyan'
}

function Show-StepHeader {
    # Numbered header, shown at the start of every step.
    param([string]$Title)

    $Script:CurrentStep++
    $line = '  ================================================================'

    Write-Host ''
    Write-Host $line -ForegroundColor Cyan
    Write-Host '    @CoNNeC SFautomate @CoNNeC  -  Windows debloat Tool' -ForegroundColor Cyan
    Write-Host "    Currently running... step $Script:CurrentStep of $Script:TotalSteps.  $Title" -ForegroundColor Cyan
    Write-Host $line -ForegroundColor Cyan
}


# ================================================================
#   SECTION 3 - Logging and result records
# ================================================================

function Add-LogEntry {
    # Appends one CSV row. .NET is used for writing so that the log is
    # also written during a dry-run (-WhatIf would block Add-Content).
    param(
        [string]$Module,
        [string]$Item,
        [string]$Identifier = '',
        [string]$ResolvedIdentity = '',
        [string]$Action = '',
        [string]$PreviousState = '',
        [string]$ResultState = '',
        [string]$Outcome = '',
        [bool]$RebootRequired = $false,
        [string]$Detail = '',
        [string]$ErrorText = ''
    )

    $entry = [PSCustomObject][ordered]@{
        Timestamp        = (Get-Date).ToString('o')
        Identity         = $Script:IdentityName
        DryRun           = $Script:IsDryRun
        Module           = $Module
        Item             = $Item
        Identifier       = $Identifier
        ResolvedIdentity = $ResolvedIdentity
        Action           = $Action
        PreviousState    = $PreviousState
        ResultState      = $ResultState
        Outcome          = $Outcome
        RebootRequired   = $RebootRequired
        Detail           = $Detail -replace '\s+', ' '
        Error            = $ErrorText -replace '\s+', ' '
    }

    $csvLines = @($entry | ConvertTo-Csv -NoTypeInformation)
    if (-not [System.IO.File]::Exists($Script:LogPath)) {
        [System.IO.File]::AppendAllText($Script:LogPath, $csvLines[0] + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
    }
    [System.IO.File]::AppendAllText($Script:LogPath, $csvLines[1] + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
}

function Add-Result {
    # The single place where an item gets its final outcome. Log, console
    # and overview all use this record, so they cannot disagree.
    #
    # Outcomes: Success     changed and verified
    #           AlreadyDone was already in the wanted state
    #           NotPresent  does not exist on this system
    #           Skipped     protected, ambiguous, blocked or not approved
    #           Failed      attempted or inspected, but not verified
    #           DryRun      would have been changed
    param(
        [string]$Module,
        [string]$Item,
        [string]$Identifier,
        [string]$ResolvedIdentity = '',
        [string]$Action,
        [string]$PreviousState = '',
        [string]$ResultState = '',
        [ValidateSet('Success', 'AlreadyDone', 'NotPresent', 'Skipped', 'Failed', 'DryRun')]
        [string]$Outcome,
        [bool]$RebootRequired = $false,
        [string]$Detail = '',
        [string]$ErrorText = ''
    )

    Add-LogEntry @PSBoundParameters

    $Script:Results.Add([PSCustomObject]@{
        Module         = $Module
        Item           = $Item
        Identifier     = $Identifier
        Outcome        = $Outcome
        RebootRequired = $RebootRequired
        Detail         = $Detail
    })

    $levels = @{
        Success     = 'SUCCESS'
        AlreadyDone = 'SKIPPED'
        NotPresent  = 'SKIPPED'
        Skipped     = 'SKIPPED'
        Failed      = 'FAILED'
        DryRun      = 'INFO'
    }
    Write-Status -Level $levels[$Outcome] -Message "$Item - $Detail"
    if ($ErrorText) {
        Write-Status -Level 'NEUTRAL' -Message "          $ErrorText"
    }
}


# ================================================================
#   SECTION 4 - Configuration
# ================================================================

function Test-ProtectedPackage {
    # True when a package name is on the protected list.
    param(
        [string]$PackageName,
        [hashtable]$Configuration
    )

    if ($Configuration['ProtectedPackageNames'] -contains $PackageName) {
        return $true
    }
    foreach ($prefix in $Configuration['ProtectedPackagePrefixes']) {
        if ($PackageName.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Assert-ConfigurationSection {
    # Stops the run when a list has missing values, wildcards or duplicates.
    param(
        [hashtable]$Configuration,
        [string]$SectionName,
        [string]$IdentifierKey,
        [string[]]$RequiredKeys,
        [string[]]$AllowedActions
    )

    if (-not $Configuration.ContainsKey($SectionName)) {
        throw "Configuration: section '$SectionName' is missing."
    }

    $seenIdentifiers = @{}
    foreach ($entry in $Configuration[$SectionName]) {
        foreach ($key in $RequiredKeys) {
            if (-not $entry.ContainsKey($key)) {
                throw "Configuration: an entry in '$SectionName' has no '$key'."
            }
        }
        if ($AllowedActions -notcontains $entry['Action']) {
            throw "Configuration: '$($entry['DisplayName'])' has the unknown Action '$($entry['Action'])'."
        }

        $identifiers = @($entry[$IdentifierKey])
        if ($identifiers.Count -eq 0) {
            throw "Configuration: '$($entry['DisplayName'])' has no $IdentifierKey."
        }
        foreach ($identifier in $identifiers) {
            if ($identifier -notmatch '^[A-Za-z0-9._-]+$') {
                throw "Configuration: '$identifier' is not an exact name (wildcards are not allowed)."
            }
            if ($seenIdentifiers.ContainsKey($identifier)) {
                throw "Configuration: '$identifier' is listed twice in '$SectionName'."
            }
            $seenIdentifiers[$identifier] = $true
        }
    }
}

function Import-Configuration {
    # Loads the target lists (data only, no code) and validates them.
    $configurationPath = Join-Path $PSScriptRoot 'SFautomate.config.psd1'
    $configuration = Import-PowerShellDataFile -LiteralPath $configurationPath

    foreach ($key in @('ProtectedPackageNames', 'ProtectedPackagePrefixes')) {
        if (-not $configuration.ContainsKey($key) -or @($configuration[$key]).Count -eq 0) {
            throw "Configuration: '$key' is missing or empty."
        }
    }

    Assert-ConfigurationSection -Configuration $configuration -SectionName 'Applications' -IdentifierKey 'PackageName' `
        -RequiredKeys @('DisplayName', 'PackageName', 'PublisherId', 'Action') -AllowedActions @('Remove', 'Review')
    Assert-ConfigurationSection -Configuration $configuration -SectionName 'Services' -IdentifierKey 'ServiceName' `
        -RequiredKeys @('DisplayName', 'ServiceName', 'Action', 'Guard', 'Note') -AllowedActions @('Disable', 'Review')
    Assert-ConfigurationSection -Configuration $configuration -SectionName 'Features' -IdentifierKey 'FeatureNames' `
        -RequiredKeys @('DisplayName', 'FeatureNames', 'Action', 'Note') -AllowedActions @('Disable', 'Review')

    return $configuration
}


# ================================================================
#   SECTION 5 - System and identity checks (read-only)
# ================================================================

function Test-Administrator {
    $identity  = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object System.Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-SystemInformation {
    $operatingSystem = Get-CimInstance -ClassName Win32_OperatingSystem
    $versionKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $updateRevision = (Get-ItemProperty -LiteralPath $versionKey -Name 'UBR').UBR

    return [PSCustomObject]@{
        Caption       = $operatingSystem.Caption
        BuildNumber   = [int]$operatingSystem.BuildNumber
        FullBuild     = "$($operatingSystem.BuildNumber).$updateRevision"
        IsWorkstation = ($operatingSystem.ProductType -eq 1)
    }
}

function Assert-SupportedSystem {
    param([object]$SystemInformation)

    if (-not $SystemInformation.IsWorkstation -or $SystemInformation.BuildNumber -lt 22000) {
        throw "Windows 11 is required. Found: $($SystemInformation.Caption), build $($SystemInformation.FullBuild)."
    }
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Please use the 64-bit Windows PowerShell, not the (x86) version.'
    }
}

function Get-SessionUserProblem {
    # Module A must run as the person who is signed in. If PowerShell was
    # elevated with ANOTHER account, "current user" would be that account.
    # The owner of explorer.exe in this session is the signed-in user.
    # Returns a reason text, or an empty string when everything is fine.
    $sessionId  = (Get-Process -Id $PID).SessionId
    $currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $explorerProcesses = @(Get-CimInstance -ClassName Win32_Process -Filter "Name='explorer.exe' AND SessionId=$sessionId")

    $ownerSids = @()
    foreach ($process in $explorerProcesses) {
        # A read-only query. -WhatIf:$false lets it run in a dry-run too.
        $owner = Invoke-CimMethod -InputObject $process -MethodName 'GetOwnerSid' -WhatIf:$false -Confirm:$false
        if ($owner.Sid) {
            $ownerSids += $owner.Sid
        }
    }

    if ($ownerSids -contains $currentSid) {
        return ''
    }
    if ($ownerSids.Count -eq 0) {
        return 'the signed-in desktop user could not be determined'
    }
    return "PowerShell runs as '$Script:IdentityName', but another user is signed in"
}


# ================================================================
#   SECTION 6 - Module A: Application cleanup (current user)
# ================================================================

function Get-InstalledPackage {
    # Without -AllUsers this returns packages of the current user only.
    param([string]$PackageName)

    return Get-AppxPackage -Name $PackageName -ErrorAction Stop |
        Where-Object { $_.Name -eq $PackageName }
}

function Get-PackageBlockReason {
    # Explains why a found package must not be removed ('' = may be removed).
    param(
        [object]$Package,
        [hashtable]$Application,
        [hashtable]$Configuration
    )

    if (Test-ProtectedPackage -PackageName $Package.Name -Configuration $Configuration) {
        return 'protected component'
    }
    if ($Package.IsFramework -or $Package.IsResourcePackage) {
        return 'framework, resource or dependency package'
    }
    if ($Package.NonRemovable -or "$($Package.SignatureKind)" -eq 'System') {
        return 'Windows system component'
    }
    if ($Package.PublisherId -ne $Application['PublisherId']) {
        return "unexpected publisher '$($Package.PublisherId)'"
    }
    return ''
}

function Remove-ApplicationPackage {
    # Attempts the removal. Returns error text, '' when no error occurred,
    # or 'DECLINED' when the user answered No to a -Confirm prompt.
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$PackageFullName)

    if (-not $PSCmdlet.ShouldProcess($PackageFullName, 'Remove app for current user')) {
        return 'DECLINED'
    }
    try {
        Remove-AppxPackage -Package $PackageFullName -Confirm:$false -ErrorAction Stop
        return ''
    }
    catch {
        return $_.Exception.Message
    }
}

function Invoke-ApplicationItem {
    # Runs all stages for one application.
    param(
        [hashtable]$Application,
        [hashtable]$Configuration
    )

    $packageName = $Application['PackageName']
    $record = @{
        Module     = 'Applications'
        Item       = $Application['DisplayName']
        Identifier = $packageName
        Action     = 'Remove'
    }

    # --- Approval ---
    if ($Application['Action'] -ne 'Remove') {
        Add-Result @record -Outcome 'Skipped' -Detail 'marked for review in the configuration'
        return
    }
    if (Test-ProtectedPackage -PackageName $packageName -Configuration $Configuration) {
        Add-Result @record -Outcome 'Skipped' -Detail 'protected component'
        return
    }

    # --- Detect ---
    $packages = @(Get-InstalledPackage -PackageName $packageName)
    if ($packages.Count -eq 0) {
        Add-Result @record -PreviousState 'Absent' -ResultState 'Absent' -Outcome 'NotPresent' -Detail 'not installed for this user'
        return
    }

    # --- Evaluate ---
    $record['ResolvedIdentity'] = $packages.PackageFullName -join '; '
    $record['PreviousState'] = 'Installed'
    if ($packages.Count -gt 1) {
        Add-Result @record -ResultState 'Installed' -Outcome 'Skipped' -Detail 'ambiguous: more than one package has this name'
        return
    }

    $package = $packages[0]
    $blockReason = Get-PackageBlockReason -Package $package -Application $Application -Configuration $Configuration
    if ($blockReason) {
        Add-Result @record -ResultState 'Installed' -Outcome 'Skipped' -Detail $blockReason
        return
    }

    if ($Script:IsDryRun) {
        Add-Result @record -ResultState 'Installed' -Outcome 'DryRun' -Detail "would remove $($package.PackageFullName)"
        return
    }

    # --- Remove ---
    Write-Status -Level 'INFO' -Message "Removing $($package.PackageFullName)"
    $errorText = Remove-ApplicationPackage -PackageFullName $package.PackageFullName
    if ($errorText -eq 'DECLINED') {
        Add-Result @record -ResultState 'Installed' -Outcome 'Skipped' -Detail 'declined by user'
        return
    }

    # --- Verify ---
    $remaining = @(Get-InstalledPackage -PackageName $packageName)
    if ($remaining.Count -eq 0) {
        Add-Result @record -ResultState 'Absent' -Outcome 'Success' -Detail 'removed and verified' -ErrorText $errorText
    }
    else {
        Add-Result @record -ResultState 'Installed' -Outcome 'Failed' -Detail 'still installed after the removal attempt' -ErrorText $errorText
    }
}

function Write-DesktopSoftwareInventory {
    # Lists classic desktop / OEM programs in the log for a separate,
    # reviewed workflow. Nothing is uninstalled here.
    $uninstallKeys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )

    $programCount = 0
    foreach ($uninstallKey in $uninstallKeys) {
        if (-not (Test-Path -LiteralPath $uninstallKey)) {
            continue
        }
        foreach ($programKey in @(Get-ChildItem -LiteralPath $uninstallKey)) {
            $programName = $programKey.GetValue('DisplayName')
            if (-not $programName) {
                continue
            }
            $detail = 'Version: {0}; Publisher: {1}' -f $programKey.GetValue('DisplayVersion'), $programKey.GetValue('Publisher')
            Add-LogEntry -Module 'Inventory' -Item $programName -Identifier $programKey.PSChildName -Action 'None' -Outcome 'Listed' -Detail $detail
            $programCount++
        }
    }
    Write-Status -Level 'INFO' -Message "$programCount desktop/OEM program entries listed in the log for manual review."
}

function Invoke-ApplicationModule {
    param([hashtable]$Configuration)

    Show-StepHeader -Title 'Module A: Application cleanup'

    $sessionProblem = Get-SessionUserProblem
    foreach ($application in $Configuration['Applications']) {
        $record = @{
            Module     = 'Applications'
            Item       = $application['DisplayName']
            Identifier = $application['PackageName']
            Action     = 'Remove'
        }
        if ($sessionProblem) {
            Add-Result @record -Outcome 'Skipped' -Detail $sessionProblem
            continue
        }
        try {
            Invoke-ApplicationItem -Application $application -Configuration $Configuration
        }
        catch {
            Add-Result @record -ResultState 'Unknown' -Outcome 'Failed' -Detail 'unexpected error' -ErrorText $_.Exception.Message
        }
    }

    try {
        Write-DesktopSoftwareInventory
    }
    catch {
        Write-Status -Level 'WARNING' -Message "Desktop software inventory is incomplete: $($_.Exception.Message)"
        Add-LogEntry -Module 'Inventory' -Item 'Desktop software' -Outcome 'Incomplete' -ErrorText $_.Exception.Message
    }
}


# ================================================================
#   SECTION 7 - Module B: Windows services (administrator)
# ================================================================

function Get-ServiceConfiguration {
    # Native read-only equivalent of "sc query" and "sc qc".
    param([string]$ServiceName)

    return Get-CimInstance -ClassName Win32_Service -Filter "Name='$ServiceName'"
}

function Format-ServiceState {
    param([object]$Service)

    return "StartMode=$($Service.StartMode); DelayedAutoStart=$($Service.DelayedAutoStart); State=$($Service.State)"
}

function Test-VpnProfilePresent {
    # Windows stores VPN connections in rasphone.pbk, one [section] each,
    # per user and for all users.
    $phonebookSuffix = 'Microsoft\Network\Connections\Pbk\rasphone.pbk'
    $phonebookPaths = @(Join-Path $env:ProgramData $phonebookSuffix)
    foreach ($userProfile in @(Get-CimInstance -ClassName Win32_UserProfile -Filter 'Special=False')) {
        if ($userProfile.LocalPath) {
            $phonebookPaths += Join-Path $userProfile.LocalPath "AppData\Roaming\$phonebookSuffix"
        }
    }

    foreach ($phonebookPath in $phonebookPaths) {
        if ((Test-Path -LiteralPath $phonebookPath) -and
            (Select-String -LiteralPath $phonebookPath -Pattern '^\s*\[' -Quiet)) {
            return $true
        }
    }
    return $false
}

function Get-ServiceBlockReason {
    # Explains why a service must not be disabled here ('' = may be disabled).
    param([hashtable]$ServiceEntry)

    switch ($ServiceEntry['Guard']) {
        '' { }
        'NotDomainJoined' {
            if ((Get-CimInstance -ClassName Win32_ComputerSystem).PartOfDomain) {
                return 'this computer is joined to a domain'
            }
        }
        'NoVpnProfile' {
            if (Test-VpnProfilePresent) {
                return 'a Windows VPN or dial-up profile exists'
            }
        }
        default {
            return "unknown Guard '$($ServiceEntry['Guard'])' in the configuration"
        }
    }

    $dependentServices = @((Get-Service -Name $ServiceEntry['ServiceName']).DependentServices)
    $runningDependents = @($dependentServices | Where-Object { $_.Status -ne 'Stopped' })
    if ($runningDependents.Count -gt 0) {
        return "dependency: in use by running service(s) $($runningDependents.Name -join ', ')"
    }
    return ''
}

function Disable-WindowsService {
    # Stops the service and sets its start type to Disabled. The service
    # registration is never deleted. Returns error text, '' or 'DECLINED'.
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$ServiceName)

    if (-not $PSCmdlet.ShouldProcess($ServiceName, 'Stop service and set start type to Disabled')) {
        return 'DECLINED'
    }

    $messages = @()

    # A service that refuses to stop can still be disabled for the next boot.
    try {
        $controller = Get-Service -Name $ServiceName
        if ($controller.Status -ne 'Stopped') {
            Stop-Service -Name $ServiceName -NoWait -Confirm:$false -ErrorAction Stop
            $controller.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(30))
        }
    }
    catch {
        $messages += "Stop: $($_.Exception.Message)"
    }

    try {
        Set-Service -Name $ServiceName -StartupType Disabled -Confirm:$false -ErrorAction Stop
    }
    catch {
        $messages += "Disable: $($_.Exception.Message)"
    }
    return $messages -join ' | '
}

function Invoke-ServiceItem {
    # Runs all stages for one service.
    param([hashtable]$ServiceEntry)

    $serviceName = $ServiceEntry['ServiceName']
    $record = @{
        Module     = 'Services'
        Item       = $ServiceEntry['DisplayName']
        Identifier = $serviceName
        Action     = 'Disable'
    }

    # --- Approval ---
    if ($ServiceEntry['Action'] -ne 'Disable') {
        Add-Result @record -Outcome 'Skipped' -Detail 'marked for review in the configuration'
        return
    }

    # --- Detect ---
    $service = Get-ServiceConfiguration -ServiceName $serviceName
    if (-not $service) {
        Add-Result @record -Outcome 'NotPresent' -Detail 'service does not exist on this system'
        return
    }

    # --- Evaluate ---
    $previousState = Format-ServiceState -Service $service
    $record['ResolvedIdentity'] = "$($service.Name) ($($service.DisplayName))"
    $record['PreviousState'] = $previousState

    if ($service.StartMode -eq 'Disabled') {
        Add-Result @record -ResultState $previousState -Outcome 'AlreadyDone' -Detail 'already disabled'
        return
    }

    $blockReason = Get-ServiceBlockReason -ServiceEntry $ServiceEntry
    if ($blockReason) {
        Add-Result @record -ResultState $previousState -Outcome 'Skipped' -Detail $blockReason
        return
    }

    if ($Script:IsDryRun) {
        Add-Result @record -ResultState $previousState -Outcome 'DryRun' -Detail "would stop and disable. $($ServiceEntry['Note'])"
        return
    }

    # --- Disable (the original configuration is logged first) ---
    Write-Status -Level 'INFO' -Message "Disabling $serviceName. $($ServiceEntry['Note'])"
    Add-LogEntry @record -Outcome 'Attempt' -Detail 'original configuration recorded before the change'
    $errorText = Disable-WindowsService -ServiceName $serviceName
    if ($errorText -eq 'DECLINED') {
        Add-Result @record -ResultState $previousState -Outcome 'Skipped' -Detail 'declined by user'
        return
    }

    # --- Verify ---
    $service = Get-ServiceConfiguration -ServiceName $serviceName
    $resultState = Format-ServiceState -Service $service
    if ($service.StartMode -ne 'Disabled') {
        Add-Result @record -ResultState $resultState -Outcome 'Failed' -Detail "not disabled ($resultState)" -ErrorText $errorText
    }
    elseif ($service.State -ne 'Stopped') {
        Add-Result @record -ResultState $resultState -Outcome 'Success' -RebootRequired $true `
            -Detail 'disabled and verified, but still running until the next restart' -ErrorText $errorText
    }
    else {
        Add-Result @record -ResultState $resultState -Outcome 'Success' -Detail 'disabled and verified' -ErrorText $errorText
    }
}

function Invoke-ServiceModule {
    param(
        [hashtable]$Configuration,
        [bool]$IsAdministrator
    )

    Show-StepHeader -Title 'Module B: Windows services'

    foreach ($serviceEntry in $Configuration['Services']) {
        $record = @{
            Module     = 'Services'
            Item       = $serviceEntry['DisplayName']
            Identifier = $serviceEntry['ServiceName']
            Action     = 'Disable'
        }
        if (-not $IsAdministrator) {
            Add-Result @record -Outcome 'Skipped' -Detail 'administrator rights required'
            continue
        }
        try {
            Invoke-ServiceItem -ServiceEntry $serviceEntry
        }
        catch {
            Add-Result @record -ResultState 'Unknown' -Outcome 'Failed' -Detail 'unexpected error' -ErrorText $_.Exception.Message
        }
    }
}


# ================================================================
#   SECTION 8 - Module C: Windows optional features (administrator)
# ================================================================

function Get-FeatureState {
    param([string]$FeatureName)

    return "$((Get-WindowsOptionalFeature -Online -FeatureName $FeatureName -ErrorAction Stop).State)"
}

function Disable-OptionalFeature {
    # Disables one feature. The payload stays on disk so that it can be
    # enabled again, and Windows is not restarted.
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$FeatureName)

    $response = [PSCustomObject]@{ Declined = $false; RestartNeeded = $false; ErrorText = '' }

    if (-not $PSCmdlet.ShouldProcess($FeatureName, 'Disable Windows optional feature')) {
        $response.Declined = $true
        return $response
    }
    try {
        $dismResult = Disable-WindowsOptionalFeature -Online -FeatureName $FeatureName -NoRestart -ErrorAction Stop
        if ($dismResult -and $dismResult.PSObject.Properties['RestartNeeded']) {
            $response.RestartNeeded = [bool]$dismResult.RestartNeeded
        }
    }
    catch {
        $response.ErrorText = $_.Exception.Message
    }
    return $response
}

function Invoke-FeatureItem {
    # Runs all stages for one optional feature.
    param(
        [hashtable]$FeatureEntry,
        [string[]]$AvailableFeatureNames
    )

    $record = @{
        Module     = 'Features'
        Item       = $FeatureEntry['DisplayName']
        Identifier = $FeatureEntry['FeatureNames'] -join ' / '
        Action     = 'Disable'
    }

    # --- Approval ---
    if ($FeatureEntry['Action'] -ne 'Disable') {
        Add-Result @record -Outcome 'Skipped' -Detail 'marked for review in the configuration'
        return
    }

    # --- Detect: the internal name must exist on this build ---
    $matchingNames = @($AvailableFeatureNames | Where-Object { $FeatureEntry['FeatureNames'] -contains $_ })
    if ($matchingNames.Count -eq 0) {
        Add-Result @record -Outcome 'NotPresent' -Detail 'feature name does not exist on this Windows build'
        return
    }
    if ($matchingNames.Count -gt 1) {
        Add-Result @record -Outcome 'Skipped' -Detail "ambiguous: $($matchingNames -join ', ')"
        return
    }

    # --- Evaluate ---
    $featureName = $matchingNames[0]
    $previousState = Get-FeatureState -FeatureName $featureName
    $record['ResolvedIdentity'] = $featureName
    $record['PreviousState'] = $previousState

    if ($previousState -eq 'DisablePending') {
        Add-Result @record -ResultState $previousState -Outcome 'AlreadyDone' -RebootRequired $true -Detail 'already disabled, restart pending'
        return
    }
    if (@('Disabled', 'DisabledWithPayloadRemoved') -contains $previousState) {
        Add-Result @record -ResultState $previousState -Outcome 'AlreadyDone' -Detail 'already disabled'
        return
    }
    if (@('Enabled', 'EnablePending') -notcontains $previousState) {
        Add-Result @record -ResultState $previousState -Outcome 'Skipped' -Detail "unclear feature state '$previousState'"
        return
    }

    if ($Script:IsDryRun) {
        Add-Result @record -ResultState $previousState -Outcome 'DryRun' -Detail "would disable $featureName. $($FeatureEntry['Note'])"
        return
    }

    # --- Disable ---
    Write-Status -Level 'INFO' -Message "Disabling $featureName. $($FeatureEntry['Note'])"
    Add-LogEntry @record -Outcome 'Attempt' -Detail 'original state recorded before the change'
    $response = Disable-OptionalFeature -FeatureName $featureName
    if ($response.Declined) {
        Add-Result @record -ResultState $previousState -Outcome 'Skipped' -Detail 'declined by user'
        return
    }

    # --- Verify ---
    $resultState = Get-FeatureState -FeatureName $featureName
    $rebootRequired = $response.RestartNeeded -or ($resultState -eq 'DisablePending')
    if (@('Disabled', 'DisabledWithPayloadRemoved', 'DisablePending') -contains $resultState) {
        $detail = 'disabled and verified'
        if ($rebootRequired) {
            $detail += ', restart pending'
        }
        Add-Result @record -ResultState $resultState -Outcome 'Success' -RebootRequired $rebootRequired -Detail $detail -ErrorText $response.ErrorText
    }
    else {
        Add-Result @record -ResultState $resultState -Outcome 'Failed' -RebootRequired $rebootRequired `
            -Detail "not disabled (state: $resultState)" -ErrorText $response.ErrorText
    }
}

function Invoke-FeatureModule {
    param(
        [hashtable]$Configuration,
        [bool]$IsAdministrator
    )

    Show-StepHeader -Title 'Module C: Windows optional features'

    # Discover the real feature names of this build once.
    $availableFeatureNames = @()
    $discoveryError = ''
    if ($IsAdministrator) {
        Write-Status -Level 'INFO' -Message 'Reading the optional features of this Windows build...'
        try {
            $availableFeatureNames = @(Get-WindowsOptionalFeature -Online -ErrorAction Stop | ForEach-Object { $_.FeatureName })
            if ($availableFeatureNames.Count -eq 0) {
                $discoveryError = 'Windows returned an empty feature list.'
            }
        }
        catch {
            $discoveryError = $_.Exception.Message
        }
    }

    foreach ($featureEntry in $Configuration['Features']) {
        $record = @{
            Module     = 'Features'
            Item       = $featureEntry['DisplayName']
            Identifier = $featureEntry['FeatureNames'] -join ' / '
            Action     = 'Disable'
        }
        if (-not $IsAdministrator) {
            Add-Result @record -Outcome 'Skipped' -Detail 'administrator rights required'
            continue
        }
        if ($discoveryError) {
            Add-Result @record -ResultState 'Unknown' -Outcome 'Failed' -Detail 'feature list could not be read' -ErrorText $discoveryError
            continue
        }
        try {
            Invoke-FeatureItem -FeatureEntry $featureEntry -AvailableFeatureNames $availableFeatureNames
        }
        catch {
            Add-Result @record -ResultState 'Unknown' -Outcome 'Failed' -Detail 'unexpected error' -ErrorText $_.Exception.Message
        }
    }
}


# ================================================================
#   SECTION 9 - End-of-run overview
# ================================================================

function Get-OutcomeCount {
    param(
        [string]$Module,
        [string[]]$Outcome
    )

    return @($Script:Results | Where-Object { $_.Module -eq $Module -and $Outcome -contains $_.Outcome }).Count
}

function Write-OverviewLine {
    # Shows one overview line and writes the same text to the log.
    param(
        [string]$Label,
        [string]$Text,
        [string]$Level = 'NEUTRAL'
    )

    Write-Status -Level $Level -Message ('{0,-13}: {1}' -f $Label, $Text)
    Add-LogEntry -Module 'Summary' -Item $Label -Detail $Text
}

function Show-ModuleOverview {
    # Counts come from the result records only. Every record has exactly
    # one outcome, so the numbers always add up to "requested".
    param([string]$Module)

    $requested   = @($Script:Results | Where-Object { $_.Module -eq $Module }).Count
    $succeeded   = Get-OutcomeCount -Module $Module -Outcome 'Success'
    $alreadyDone = Get-OutcomeCount -Module $Module -Outcome 'AlreadyDone'
    $notPresent  = Get-OutcomeCount -Module $Module -Outcome 'NotPresent'
    $skipped     = Get-OutcomeCount -Module $Module -Outcome 'Skipped'
    $failed      = Get-OutcomeCount -Module $Module -Outcome 'Failed'
    $dryRun      = Get-OutcomeCount -Module $Module -Outcome 'DryRun'

    if ($Module -eq 'Applications') {
        $text = "requested $requested / removed $succeeded / not present $notPresent / skipped $skipped / failed $failed / dry-run $dryRun"
    }
    else {
        $text = "requested $requested / disabled $succeeded / already disabled $alreadyDone / not present $notPresent / skipped $skipped / failed $failed / dry-run $dryRun"
    }
    if ($Module -eq 'Features') {
        $rebootPending = @($Script:Results | Where-Object { $_.Module -eq $Module -and $_.RebootRequired }).Count
        $text += " / reboot pending $rebootPending"
    }

    $level = 'NEUTRAL'
    if ($failed -gt 0) {
        $level = 'FAILED'
    }
    Write-OverviewLine -Label $Module -Text $text -Level $level
}

function Show-Overview {
    param(
        [string[]]$SelectedModules,
        [object]$SystemInformation,
        [bool]$IsAdministrator
    )

    Show-StepHeader -Title 'Overview'

    foreach ($moduleName in $SelectedModules) {
        Show-ModuleOverview -Module $moduleName
    }

    # Names that could not be resolved, dependencies and other open items.
    # An app that is simply not installed is a normal result, not an issue.
    $unresolvedItems = @($Script:Results | Where-Object {
        $_.Outcome -eq 'Skipped' -or ($_.Outcome -eq 'NotPresent' -and $_.Module -ne 'Applications')
    })
    Write-Host ''
    if ($unresolvedItems.Count -eq 0) {
        Write-OverviewLine -Label 'Unresolved' -Text 'none'
    }
    foreach ($unresolvedItem in $unresolvedItems) {
        Write-OverviewLine -Label 'Unresolved' -Text "$($unresolvedItem.Item) [$($unresolvedItem.Identifier)] - $($unresolvedItem.Detail)" -Level 'WARNING'
    }

    $mode = 'live run'
    if ($Script:IsDryRun) {
        $mode = 'DRY-RUN, nothing was changed'
    }
    $elevation = 'not elevated'
    if ($IsAdministrator) {
        $elevation = 'administrator'
    }

    Write-Host ''
    Write-OverviewLine -Label 'Mode' -Text $mode
    Write-OverviewLine -Label 'Started' -Text $Script:StartTime.ToString('yyyy-MM-dd HH:mm:ss zzz')
    Write-OverviewLine -Label 'Finished' -Text (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
    Write-OverviewLine -Label 'OS build' -Text "$($SystemInformation.Caption), $($SystemInformation.FullBuild)"
    Write-OverviewLine -Label 'Elevation' -Text $elevation
    Write-OverviewLine -Label 'Log file' -Text $Script:LogPath

    $rebootItems = @($Script:Results | Where-Object { $_.RebootRequired })
    if ($rebootItems.Count -gt 0) {
        # ForEach-Object is needed: "$rebootItems.Item" would address the array indexer.
        $rebootNames = @($rebootItems | ForEach-Object { $_.Item })
        Write-OverviewLine -Label 'Reboot' -Text "recommended, because of: $($rebootNames -join ', ')" -Level 'WARNING'
    }
    else {
        Write-OverviewLine -Label 'Reboot' -Text 'not required by this run'
    }
}


# ================================================================
#   SECTION 10 - Main program
# ================================================================

$exitCode = 0
$originalBackground = $null
try {
    $originalBackground = $Host.UI.RawUI.BackgroundColor
}
catch {
    Write-Verbose 'This console does not expose its colours.'
}

try {
    $selectedModules = @($Module)
    if ($Module -eq 'All') {
        $selectedModules = @('Applications', 'Services', 'Features')
    }
    $Script:TotalSteps = $selectedModules.Count + 2   # system check + modules + overview

    Show-StartBanner

    # --- System check: any problem here stops the run before a change ---
    Show-StepHeader -Title 'System check'
    $configuration     = Import-Configuration
    $systemInformation = Get-SystemInformation
    Assert-SupportedSystem -SystemInformation $systemInformation
    $isAdministrator   = Test-Administrator

    Add-LogEntry -Module 'Run' -Item 'Start' -Outcome 'Started' `
        -Detail "Version $Script:ToolVersion; modules: $($selectedModules -join ', '); OS build $($systemInformation.FullBuild); administrator: $isAdministrator"

    Write-Status -Level 'INFO' -Message "User      : $Script:IdentityName"
    Write-Status -Level 'INFO' -Message "System    : $($systemInformation.Caption), build $($systemInformation.FullBuild)"
    Write-Status -Level 'INFO' -Message "Elevated  : $isAdministrator"
    if ($Script:IsDryRun) {
        Write-Status -Level 'WARNING' -Message 'DRY-RUN: nothing will be changed.'
    }

    # --- Modules ---
    if ($selectedModules -contains 'Applications') {
        Invoke-ApplicationModule -Configuration $configuration
    }
    if ($selectedModules -contains 'Services') {
        Invoke-ServiceModule -Configuration $configuration -IsAdministrator $isAdministrator
    }
    if ($selectedModules -contains 'Features') {
        Invoke-FeatureModule -Configuration $configuration -IsAdministrator $isAdministrator
    }

    # --- Overview ---
    Show-Overview -SelectedModules $selectedModules -SystemInformation $systemInformation -IsAdministrator $isAdministrator
    if (@($Script:Results | Where-Object { $_.Outcome -eq 'Failed' }).Count -gt 0) {
        $exitCode = 1
    }
    Show-GoodbyeBanner
}
catch {
    $exitCode = 2
    Write-Status -Level 'FAILED' -Message "Stopped early: $($_.Exception.Message)"
    Write-Status -Level 'NEUTRAL' -Message "Items finished before the stop: $($Script:Results.Count). See $Script:LogPath if it exists."
}
finally {
    if ($null -ne $originalBackground) {
        $Host.UI.RawUI.BackgroundColor = $originalBackground
    }
}

exit $exitCode
