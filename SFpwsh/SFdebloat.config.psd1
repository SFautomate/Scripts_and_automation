# ================================================================
#   @CoNNeC SFautomate @CoNNeC  -  Windows debloat Tool
#   Target lists. This is the ONLY file to edit when adding or
#   removing items.
# ================================================================
#
#   HOW TO EDIT
#     Add an item    : copy a line, change the values.
#     Pause an item  : set Action to 'Review' (it is reported as SKIPPED).
#     Remove an item : delete the line.
#
#   This file is data only. Names are always matched exactly;
#   wildcards are rejected when the script starts.
# ================================================================

@{
    # ------------------------------------------------------------
    #   MODULE A - Applications (current user only)
    #   Action      : 'Remove' or 'Review'
    #   PublisherId : last part of the PackageFamilyName. A package with
    #                 the right name but another publisher is skipped.
    # ------------------------------------------------------------
    Applications = @(
        @{ DisplayName = 'Clipchamp';                      PackageName = 'Clipchamp.Clipchamp';                    PublisherId = 'yxz26nhyzhsrt'; Action = 'Remove' }
        @{ DisplayName = 'Microsoft News';                 PackageName = 'Microsoft.BingNews';                     PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Microsoft Solitaire Collection'; PackageName = 'Microsoft.MicrosoftSolitaireCollection'; PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Xbox Gaming App';                PackageName = 'Microsoft.GamingApp';                    PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Xbox Game Bar';                  PackageName = 'Microsoft.XboxGamingOverlay';            PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Xbox Game Bar UI';               PackageName = 'Microsoft.XboxGameOverlay';              PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Xbox Speech to Text Overlay';    PackageName = 'Microsoft.XboxSpeechToTextOverlay';      PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Feedback Hub';                   PackageName = 'Microsoft.WindowsFeedbackHub';           PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Windows Maps';                   PackageName = 'Microsoft.WindowsMaps';                  PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Microsoft Teams (legacy)';       PackageName = 'MicrosoftTeams';                         PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Microsoft Teams (new client)';   PackageName = 'MSTeams';                                PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Microsoft To Do';                PackageName = 'Microsoft.Todos';                        PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
        @{ DisplayName = 'Phone Link';                     PackageName = 'Microsoft.YourPhone';                    PublisherId = '8wekyb3d8bbwe'; Action = 'Remove' }
    )

    # Safety net: these are refused even if someone adds them above.
    ProtectedPackageNames = @(
        'Microsoft.WindowsStore'
        'Microsoft.StorePurchaseApp'
        'Microsoft.DesktopAppInstaller'
        'Microsoft.SecHealthUI'
        'Microsoft.WindowsTerminal'
        'Microsoft.WindowsCalculator'
        'Microsoft.WindowsNotepad'
        'Microsoft.Paint'
        'Microsoft.ScreenSketch'
        'Microsoft.Windows.Photos'
        'MicrosoftWindows.Client.WebExperience'
        'Microsoft.XboxIdentityProvider'
        'Microsoft.Xbox.TCUI'
    )

    # Prefixes are used ONLY to refuse packages, never to select them.
    ProtectedPackagePrefixes = @(
        'Microsoft.VCLibs'
        'Microsoft.UI.Xaml'
        'Microsoft.NET'
        'Microsoft.WindowsAppRuntime'
        'MicrosoftCorporationII.WinAppRuntime'
        'Microsoft.WinAppRuntime'
        'Microsoft.WebView2'
        'Microsoft.Win32WebViewHost'
        'Microsoft.MicrosoftEdge'
    )

    # ------------------------------------------------------------
    #   MODULE B - Windows services (system-wide, administrator)
    #   Action : 'Disable' or 'Review'
    #   Guard  : optional check that must pass before the change.
    #            ''                 no extra check
    #            'NotDomainJoined'  skip on domain-joined computers
    #            'NoVpnProfile'     skip if a Windows VPN profile exists
    #   Note   : side effect, shown before the change is made
    # ------------------------------------------------------------
    Services = @(
        @{ DisplayName = 'Fax';                                     ServiceName = 'Fax';        Action = 'Disable'; Guard = '';                Note = 'Windows Fax stops working.' }
        @{ DisplayName = 'SysMain';                                 ServiceName = 'SysMain';    Action = 'Disable'; Guard = '';                Note = 'Application preloading stops.' }
        @{ DisplayName = 'Connected User Experiences and Telemetry'; ServiceName = 'DiagTrack'; Action = 'Disable'; Guard = '';                Note = 'Diagnostic data upload stops.' }
        @{ DisplayName = 'Delivery Optimization';                   ServiceName = 'DoSvc';      Action = 'Disable'; Guard = '';                Note = 'Can affect Store and Windows Update downloads. Windows may deny this change.' }
        @{ DisplayName = 'Downloaded Maps Manager';                 ServiceName = 'MapsBroker'; Action = 'Disable'; Guard = '';                Note = 'Apps lose access to offline maps.' }
        @{ DisplayName = 'Netlogon';                                ServiceName = 'Netlogon';   Action = 'Disable'; Guard = 'NotDomainJoined'; Note = 'Required for domain sign-in.' }
        @{ DisplayName = 'Parental Controls';                       ServiceName = 'WpcMonSvc';  Action = 'Disable'; Guard = '';                Note = 'Family Safety limits are no longer enforced.' }
        @{ DisplayName = 'Phone Service';                           ServiceName = 'PhoneSvc';   Action = 'Disable'; Guard = '';                Note = 'Telephony features stop working.' }
        @{ DisplayName = 'Remote Access Connection Manager';        ServiceName = 'RasMan';     Action = 'Disable'; Guard = 'NoVpnProfile';    Note = 'Windows VPN and dial-up connections stop working.' }
        @{ DisplayName = 'Smart Card';                              ServiceName = 'SCardSvr';   Action = 'Disable'; Guard = '';                Note = 'Smart card readers and smart card sign-in stop working.' }
    )

    # ------------------------------------------------------------
    #   MODULE C - Windows optional features (system-wide, administrator)
    #   Action       : 'Disable' or 'Review'
    #   FeatureNames : candidate internal names. Exactly one must exist
    #                  on the target build, otherwise the item is skipped.
    # ------------------------------------------------------------
    Features = @(
        @{ DisplayName = 'Work Folders Client';                        FeatureNames = @('WorkFolders-Client');                          Action = 'Disable'; Note = 'Work Folders sync stops.' }
        @{ DisplayName = 'Media Features';                             FeatureNames = @('MediaPlayback');                               Action = 'Disable'; Note = 'Also turns off child features such as Windows Media Player Legacy.' }
        @{ DisplayName = 'Internet Printing Client';                   FeatureNames = @('Printing-Foundation-InternetPrinting-Client'); Action = 'Disable'; Note = 'Printing to http/https (IPP) printers stops.' }
        @{ DisplayName = 'Remote Differential Compression API Support'; FeatureNames = @('MSRDC-Infrastructure', 'MSRDC');              Action = 'Disable'; Note = 'Programs using the RDC API lose it.' }
        @{ DisplayName = 'SMB Direct';                                 FeatureNames = @('SmbDirect');                                   Action = 'Disable'; Note = 'RDMA file sharing stops; normal SMB is unaffected.' }
        @{ DisplayName = 'WCF Services: TCP Port Sharing';             FeatureNames = @('WCF-TCP-PortSharing45');                       Action = 'Disable'; Note = 'Net.TCP port sharing for WCF applications stops.' }
    )
}
