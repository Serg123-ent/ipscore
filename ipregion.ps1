#Requires -Version 5.1
<#
.SYNOPSIS
    Shows how GeoIP databases, popular platforms, CDNs and AI services see this host over IPv4 and IPv6.
    PowerShell 5.1 (Windows) adaptation of https://github.com/vernette/ipregion
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Ensure UTF-8 console output for Unicode box-drawing and status symbols
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
} catch {
}

#region Constants

$SCRIPT_NAME = 'ipregion.ps1'
$SCRIPT_URL = 'https://github.com/vernette/ipregion'
$AUTHOR = 'vernette'
$SERVICE_GROUPS = @('platforms', 'cdn', 'availability', 'ai', 'geoip')
$ALL_GROUPS = 'all'
$DEFAULT_TIMEOUT = 5
$DEFAULT_YOUTUBE_LANG = 'ru'

$MAX_PARALLEL_JOBS = 16
$JSON_VERSION = 2
$JSON_SCHEMA_URL = 'https://raw.githubusercontent.com/vernette/ipregion/master/schema/ipregion-v2.schema.json'

# Box drawing & symbols (ASCII-safe via [char] for PS 5.1 encoding safety)
$CARD_TOP_LEFT     = [string][char]0x256D # ╭
$CARD_TOP_RIGHT    = [string][char]0x256E # ╮
$CARD_BOTTOM_LEFT  = [string][char]0x2570 # ╰
$CARD_BOTTOM_RIGHT = [string][char]0x256F # ╯
$CARD_SIDE         = [string][char]0x2502 # │
$CARD_HORIZONTAL   = [string][char]0x2500 # ─
$HEADER_MARK       = [string][char]0x2503 # ┃
$SUMMARY_BAR_CHAR  = [string][char]0x2501 # ━
$SUMMARY_BAR_REST  = [string][char]0x2500 # ─
$MID_DOT           = [string][char]0x00B7 # ·

$SYMBOL_YES     = [string][char]0x2713 # ✓
$SYMBOL_NO      = [string][char]0x2717 # ✗
$SYMBOL_IPBLOCK = [string][char]0x2298 # ⊘
$SYMBOL_UNKNOWN = '?'
$SYMBOL_NONE    = '-'

$SPINNER_FRAMES = @(
    [string][char]0x280B, [string][char]0x2819, [string][char]0x2839, [string][char]0x2838, [string][char]0x283C,
    [string][char]0x2834, [string][char]0x2826, [string][char]0x2827, [string][char]0x2807, [string][char]0x280F
)

$GROUP_EMOJI = @{
    'Attention'    = [char]::ConvertFromUtf32(0x1F6A8) # 🚨
    'Platforms'    = [char]::ConvertFromUtf32(0x1F4F1) # 📱
    'GeoIP'        = [char]::ConvertFromUtf32(0x1F30D) # 🌍
    'Availability' = [char]::ConvertFromUtf32(0x1F513) # 🔓
    'AI'           = [char]::ConvertFromUtf32(0x1F916) # 🤖
    'CDN'          = [char]::ConvertFromUtf32(0x1F4E1) # 📡
}
$GEOIP_AGREEMENT_EMOJI = [string][char]0x2705 # ✅

$CARD_GAP = 1
$WIDE_LEFT_CARD_WIDTH = 40
$WIDE_RIGHT_CARD_WIDTH = 39
$CARD_CONTENT_INDENT = 1
$LEGEND_INDENT = 3
$CARD_SIDES_WIDTH = 2
$CARD_TRAILING_GAP = 1
$CARD_TITLE_OFFSET = 1
$LEFT_GRID_NAME = 19
$LEFT_GRID_CELL = 8
$RIGHT_GRID_NAME = 18
$RIGHT_GRID_CELL = 8
$NAME_GAP = 2
$GEOIP_COUNTRY_WIDTH = 4
$HEADER_LABEL_WIDTH = 6
$CHECKS_BAR_MARGIN = 26
$ATTENTION_LIST_LINES = 2
$ATTENTION_EMPTY_CELL = $MID_DOT
$ATTENTION_COLLAPSE_MIN = 3
$FLAG_WIDTH = 3

$CHECKS_GOOD_PERCENT = 85
$CHECKS_FAIR_PERCENT = 65
$CHECKS_GOOD = 'good'
$CHECKS_FAIR = 'fair'
$CHECKS_POOR = 'poor'

$STATUS_YES = 'yes'
$STATUS_NO = 'no'
$STATUS_IPBLOCK = 'ipblock'
$STATUS_NONE = 'none'
$STATUS_UNKNOWN = 'unknown'

$PROXY_IP_VERSION = 'proxy'
$BOTH_IP_VERSION = 'both'
$MAXMIND_LIMIT_CELL = 'limit'

$VERDICT_NOTE = 'seen by most services'
$TIE_NOTE = 'services split evenly'
$CHECKS_PASSED_NOTE = 'checks passed'
$REGISTERED_NOTE = 'registered in'
$MAXMIND_LIMIT_HEADER_NOTE = "MaxMind daily limit used up $MID_DOT ASN from RIPE"
$MAXMIND_FAILURE_HEADER_NOTE = "MaxMind unavailable $MID_DOT ASN from RIPE"
$MAXMIND_LIMIT_SUMMARY_NOTE = 'MaxMind limit used up'
$GEOIP_AGREEMENT_NOTE = 'every service agrees'
$EXITS_NOTE = 'exits over'
$DUAL_STACK_EXITS = 'IPv4 and IPv6'
$PROXY_CHECKED_ONCE_NOTE = 'Each service is checked once, the proxy picks the protocol'
$PROXY_IGNORES_IP_VERSION_WARNING = '--ipv4 and --ipv6 are ignored with --proxy, the proxy picks the protocol'

$REASON_DNS = 'DNS error'
$REASON_CONNECT = 'connection failed'
$REASON_TIMEOUT = 'timeout'
$REASON_TLS = 'TLS error'
$REASON_PROXY = 'proxy error'
$REASON_CAPTCHA = 'captcha'
$REASON_PROXY_PICKED = 'proxy picked IPv'
$REASON_NETWORK = 'network error'
$REASON_FORBIDDEN = 'access denied'
$REASON_RATE_LIMITED = 'rate limited'
$REASON_SERVER_ERROR = 'server error'
$REASON_UNEXPECTED_RESPONSE = 'unexpected response'
$REASON_DAILY_LIMIT = 'daily limit used up'
$REASON_NO_DEMO_TOKEN = 'no demo token'
$REASON_NO_IPV6 = 'no IPv6'
$REASON_VIDEO_ADS = 'video ads'
$REASON_DIFFERENT_COUNTRY = 'different country'

$CURL_EXIT_OK = 0
$CURL_EXIT_DNS = 6
$CURL_EXIT_CONNECT = 7
$CURL_EXIT_TIMEOUT = 28
$CURL_EXIT_TLS_HANDSHAKE = 35
$CURL_EXIT_TLS_CERTIFICATE = 60
$CURL_EXIT_PROXY = 97

$HTTP_OK = 200
$HTTP_CREATED = 201
$HTTP_UNAUTHORIZED = 401
$HTTP_PAYMENT_REQUIRED = 402
$HTTP_FORBIDDEN = 403
$HTTP_TOO_MANY_REQUESTS = 429

# Service URLs & Patterns
$IPV4_IDENTITY_URLS = @(
    'https://ipv4.icanhazip.com',
    'https://api.ipify.org',
    'https://ipv4.seeip.org',
    'https://ipv4.wtfismyip.com/text'
)
$IPV6_IDENTITY_URLS = @(
    'https://ipv6.icanhazip.com',
    'https://api6.ipify.org',
    'https://ipv6.seeip.org',
    'https://ipv6.wtfismyip.com/text'
)

$USER_AGENT = 'Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0'

$CONFIG = @{
    USER_AGENT = $USER_AGENT
    MAXMIND_DEMO_PAGE_URL = 'https://www.maxmind.com/en/geoip-web-services-demo'
    MAXMIND_TOKEN_URL = 'https://www.maxmind.com/en/geoip2/demo/token'
    MAXMIND_CITY_URL = 'https://geoip.maxmind.com/geoip/v2.1/city'
    MAXMIND_CSRF_PATTERN = 'value="([0-9a-f]+)" name="csrf_token"'
    RIPESTAT_PREFIX_OVERVIEW_URL = 'https://stat.ripe.net/data/prefix-overview/data.json'
    RIPESTAT_RIR_STATS_COUNTRY_URL = 'https://stat.ripe.net/data/rir-stats-country/data.json'
    RIPE_RDAP_IP_URL = 'https://rdap.db.ripe.net/ip'

    IPINFO_IPV4_URL = 'https://ipinfo.io/widget/demo'
    IPINFO_IPV6_URL = 'https://v6.ipinfo.io/widget/demo'
    CLOUDFLARE_TRACE_URL = 'https://www.cloudflare.com/cdn-cgi/trace'
    IPREGISTRY_URL = 'https://api.ipregistry.co'
    IPREGISTRY_KEY = 'sb69ksjcajfs4c'
    IPREGISTRY_ORIGIN = 'https://ipregistry.co'
    IPAPI_CO_URL = 'https://ipapi.co'
    IPAPI_CO_REFERER = 'https://ipapi.co/'
    IFCONFIG_CO_URL = 'https://ifconfig.co/country-iso'
    IP2LOCATION_IO_URL = 'https://api.ip2location.io/'
    COUNTRY_IS_URL = 'https://api.country.is'
    GEOAPIFY_URL = 'https://api.geoapify.com/v1/ipinfo'
    GEOAPIFY_KEY = 'b8568cb9afc64fad861a69edbddb2658'
    GEOJS_URL = 'https://get.geojs.io/v1/ip/country.json'
    IPBASE_URL = 'https://api.ipbase.com/v2/info'
    IPQUERY_URL = 'https://api.ipquery.io'
    IPWHO_URL = 'https://ipwho.is'
    IP_API_URL = 'https://demo.ip-api.com/json'
    IP_API_ORIGIN = 'https://ip-api.com'

    GOOGLE_URL = 'https://accounts.google.com/v3/signin/identifier?flowName=GlifSetupAndroid'
    GOOGLE_COUNTRY_PATTERN = 'name="region" value="([^"]*)"'
    YOUTUBE_URL = 'https://www.youtube.com/sw.js_data'
    YOUTUBE_JSON_PREFIX = ")]}'"
    TWITCH_URL = 'https://gql.twitch.tv/gql'
    TWITCH_CLIENT_ID = 'kimne78kx3ncx6brgo4mv6wki5h1ko'
    TWITCH_QUERY = '[{"operationName":"VerifyEmail_CurrentUser","variables":{},"extensions":{"persistedQuery":{"version":1,"sha256Hash":"f9e7dcdf7e99c314c82d8f7f725fab5f99d1df3d7359b53c9ae122deec590198"}}}]'
    CHATGPT_URL = 'https://ab.chatgpt.com/v1/initialize'
    CHATGPT_STATSIG_API_KEY = 'client-zUdXdSTygXJdzoE0sWTkP8GKTVsUMF2IRM7ShVO2JAG'
    CHATGPT_COUNTRY_PATTERN = '"derived_fields":\{[^}]*"country":"([^"]*)"'
    CLAUDE_URL = 'https://claude.ai/api/bootstrap'
    CLAUDE_USER_AGENT = 'Claude com.anthropic.claude/1.261023.20 (Android 30) Claude/1.261023.20'
    CLAUDE_PLATFORM_HEADER = 'Anthropic-Client-Platform: android'
    NETFLIX_URL = 'https://api.fast.com/netflix/speedtest/v2?https=true&token=YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm&urlCount=1'
    SPOTIFY_URL = 'https://spclient.wg.spotify.com/signup/public/v1/account/?validate=1&key=142b583129b2df829de3656f9eb484e6'
    SPOTIFY_CLIENT_ID = '9a8d2f0ce77a4e248bb71fefcb557637'
    REDDIT_NOT_FOUND_URL = 'https://www.reddit.com/api/v1/not-found'
    REDDIT_COUNTRY_PATTERN = 'country code: ([A-Z]{2})'
    DISNEY_PLUS_URL = 'https://disney.api.edge.bamgrid.com/graph/v1/device/graphql'
    DISNEY_PLUS_API_KEY = 'ZGlzbmV5JmFuZHJvaWQmMS4wLjA.bkeb0m230uUhv8qrAXuNu39tbE_mD5EEhM_NAcohjyA'
    DISNEY_PLUS_QUERY = '{"query":"mutation registerDevice($registerDevice: RegisterDeviceInput!) { registerDevice(registerDevice: $registerDevice) { __typename } }","variables":{"registerDevice":{"applicationRuntime":"android","attributes":{"operatingSystem":"Android","operatingSystemVersion":"13"},"deviceFamily":"android","deviceLanguage":"en","deviceProfile":"phone","devicePlatformId":"android"}},"operationName":"registerDevice"}'
    TIKTOK_URL = 'https://www.tiktok.com/api/v1/web-cookie-privacy/config?appId=1988'
    APPLE_URL = 'https://gspe1-ssl.ls.apple.com/pep/gcc'
    STEAM_URL = 'https://store.steampowered.com'
    STEAM_COUNTRY_PATTERN = 'steamCountry=([^%;]*)'
    MICROSOFT_URL = 'https://login.live.com'
    MICROSOFT_COUNTRY_PATTERN = '"sRequestCountry":"([^"]*)"'
    OOKLA_URL = 'https://www.speedtest.net/api/js/config-sdk'
    JETBRAINS_URL = 'https://data.services.jetbrains.com/geo'
    PLAYSTATION_URL = 'https://www.playstation.com'
    PLAYSTATION_COUNTRY_PATTERN = 'cookie:\s*country=([^;\r\n]*)'

    CLOUDFLARE_SPEED_META_URL = 'https://speed.cloudflare.com/meta'
    CLOUDFLARE_SPEED_REFERER = 'https://speed.cloudflare.com'
    YOUTUBE_CDN_MAPPING_URL = 'https://redirector.googlevideo.com/report_mapping?di=no'
    YOUTUBE_CDN_NODE_PATTERN = '=> ([^ \r\n]+)'
    AIRPORT_CODES_URL = 'https://www.air-port-codes.com/api/v1/single'
    AIRPORT_CODES_KEY = '96dc04b3fb'
    AIRPORT_CODES_REFERER = 'https://www.air-port-codes.com/'

    GOOGLE_SOCS_COOKIE = 'Cookie: SOCS=CAI'
    ACCEPT_LANGUAGE_ENGLISH = 'Accept-Language: en-US,en;q=0.9'
    YOUTUBE_INNERTUBE_BROWSE_URL = 'https://www.youtube.com/youtubei/v1/browse'
    YOUTUBE_PREMIUM_QUERY = '{"context":{"client":{"clientName":"MWEB","clientVersion":"2.20261020.00.00","hl":"en","gl":"US"}},"browseId":"SPunlimited"}'
    YOUTUBE_PREMIUM_PURCHASE_MARKER = 'premiumPurchaseButtonRenderer'
    YOUTUBE_WATCH_URL = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'
    YOUTUBE_VIEWER_COOKIE_PREFIX = 'Cookie: SOCS=CAI; PREF=hl='
    YOUTUBE_NO_ADS_SERVICE_PREFIX = 'YouTube No Ads'
    YOUTUBE_PLAYER_RESPONSE_MARKER = 'ytInitialPlayerResponse'
    YOUTUBE_VIDEO_AD_MARKER = 'SLOT_TYPE_PLAYER_BYTES'
    YOUTUBE_AD_PROBE_LOADS = 3
    DISNEY_PLUS_FORBIDDEN_MARKER = 'Forbidden location'
    REDDIT_GUEST_URL = 'https://www.reddit.com'
    GOOGLE_SEARCH_URL = 'https://www.google.com/search?q=cats'
    GOOGLE_SEARCH_CAPTCHA_PATH = '/sorry/'
    GOOGLE_SEARCH_NO_JS_MARKER = 'enablejs'

    GEMINI_WEB_REGIONS_URL = 'https://support.google.com/gemini/answer/13575153?hl=en'
    GEMINI_API_REGIONS_URL = 'https://aistudio.google.com/docs/available-regions.md'
    CLDR_TERRITORIES_URL = 'https://cdn.jsdelivr.net/npm/cldr-localenames-full/main/en/territories.json'

    OPENAI_API_URL = 'https://api.openai.com/v1/models'
    OPENAI_API_REGION_BLOCKED_MARKER = 'unsupported_country_region_territory'
    ANTHROPIC_API_URL = 'https://api.anthropic.com/v1/models'
    ANTHROPIC_API_REGION_BLOCKED_MARKER = 'Request not allowed'
    GROK_API_URL = 'https://api.x.ai/v1/models'
    GROK_API_REGION_BLOCKED_MARKER = 'not available in your region'

    QWEN_API_URL = 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1/models'
    QWEN_CN_API_URL = 'https://dashscope.aliyuncs.com/compatible-mode/v1/models'
    KIMI_API_URL = 'https://api.moonshot.ai/v1/models'
    KIMI_CN_API_URL = 'https://api.moonshot.cn/v1/models'
    GLM_API_URL = 'https://api.z.ai/api/paas/v4/models'
    GLM_CN_API_URL = 'https://open.bigmodel.cn/api/paas/v4/models'
    MINIMAX_API_URL = 'https://api.minimax.io/v1/models'
    MINIMAX_CN_API_URL = 'https://api.minimaxi.com/v1/models'
    DOUBAO_API_URL = 'https://ark.cn-beijing.volces.com/api/v3/models'
    SILICONFLOW_API_URL = 'https://api.siliconflow.cn/v1/models'
    DEEPSEEK_API_URL = 'https://api.deepseek.com/models'
}

$PLATFORMS_CHECKS = @(
    'platforms/google', 'platforms/youtube', 'platforms/twitch', 'platforms/chatgpt',
    'platforms/claude', 'platforms/netflix', 'platforms/spotify', 'platforms/reddit',
    'platforms/disney_plus', 'platforms/tiktok', 'platforms/apple', 'platforms/steam',
    'platforms/microsoft', 'platforms/ookla', 'platforms/jetbrains', 'platforms/playstation'
)
$CDN_CHECKS = @('cdn/cloudflare', 'cdn/youtube', 'cdn/netflix')
$AVAILABILITY_CHECKS = @(
    'availability/youtube_premium', 'availability/youtube_no_ads', 'availability/google_search',
    'availability/spotify_signup', 'availability/disney_plus', 'availability/reddit_guest'
)
$AI_CHECKS = @(
    'ai/gemini_web', 'ai/gemini_api', 'ai/openai_api', 'ai/anthropic_api', 'ai/grok_api',
    'ai/qwen_api', 'ai/qwen_cn_api', 'ai/kimi_api', 'ai/kimi_cn_api',
    'ai/glm_api', 'ai/glm_cn_api', 'ai/minimax_api', 'ai/minimax_cn_api',
    'ai/doubao_api', 'ai/siliconflow_api', 'ai/deepseek_api'
)
$GEOIP_CHECKS = @(
    'geoip/maxmind', 'geoip/ripe', 'geoip/ipinfo_io', 'geoip/cloudflare',
    'geoip/ipregistry_co', 'geoip/ipapi_co', 'geoip/ifconfig_co', 'geoip/ip2location_io',
    'geoip/country_is', 'geoip/geoapify_com', 'geoip/geojs_io', 'geoip/ipbase_com',
    'geoip/ipquery_io', 'geoip/ipwho_is', 'geoip/ip_api_com'
)
$ALL_CHECKS = @() + $PLATFORMS_CHECKS + $CDN_CHECKS + $AVAILABILITY_CHECKS + $AI_CHECKS + $GEOIP_CHECKS

#endregion Constants

#region Colors & VT Support

function Enable-VirtualTerminal {
    if ([Console]::IsOutputRedirected -or $env:NO_COLOR) {
        return $false
    }
    try {
        $sig = @'
[DllImport("kernel32.dll", SetLastError = true)]
public static extern IntPtr GetStdHandle(int nStdHandle);
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
[DllImport("kernel32.dll", SetLastError = true)]
public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
'@
        $vt = Add-Type -MemberDefinition $sig -Name 'Win32VT' -Namespace 'IpRegion' -PassThru -ErrorAction SilentlyContinue
        if ($vt) {
            $handle = $vt::GetStdHandle(-11)
            $mode = [uint32]0
            if ($vt::GetConsoleMode($handle, [ref]$mode)) {
                if (($mode -band 0x0004) -eq 0) {
                    $null = $vt::SetConsoleMode($handle, ($mode -bor 0x0004))
                }
                return $true
            }
        }
    } catch {
    }
    return ($Host.UI -and $Host.UI.SupportsVirtualTerminal)
}

$USE_COLOR = Enable-VirtualTerminal
$ESC = [string][char]27
if ($USE_COLOR) {
    $C_TITLE      = "$ESC[1;36m"
    $C_BADGE      = "$ESC[1;30;46m"
    $C_BADGE_FAIR = "$ESC[1;30;43m"
    $C_BADGE_POOR = "$ESC[1;30;41m"
    $C_BAR        = "$ESC[0;36m"
    $C_BAR_FAIR   = "$ESC[0;33m"
    $C_BAR_POOR   = "$ESC[0;31m"
    $C_VALUE      = "$ESC[1m"
    $C_DIM        = "$ESC[0;90m"
    $C_YES        = "$ESC[1;32m"
    $C_NO         = "$ESC[1;31m"
    $C_WARN       = "$ESC[1;33m"
    $C_RESET      = "$ESC[0m"
} else {
    $C_TITLE = ''; $C_BADGE = ''; $C_BADGE_FAIR = ''; $C_BADGE_POOR = ''
    $C_BAR = ''; $C_BAR_FAIR = ''; $C_BAR_POOR = ''; $C_VALUE = ''
    $C_DIM = ''; $C_YES = ''; $C_NO = ''; $C_WARN = ''; $C_RESET = ''
}

#endregion Colors & VT Support

#region CLI & Options

$State = @{
    Verbose         = $false
    Debug           = $false
    JsonOutput      = $false
    RequestedGroups = [System.Collections.Generic.List[string]]::new()
    RequestedServices = [System.Collections.Generic.List[string]]::new()
    Timeout         = $DEFAULT_TIMEOUT
    YouTubeLang     = $DEFAULT_YOUTUBE_LANG
    IPv4Only        = $false
    IPv6Only        = $false
    ProxyAddr       = ''
    InterfaceName   = ''
    ShowEmoji       = $false
    CountryExtra    = 0
    GeoipBreakdown  = $false
    ShowAttention   = $true
    WorkDir         = ''
    ExternalIPv4    = ''
    ExternalIPv6    = ''
    MaxMindToken    = ''
    MaxMindTokenFailure = ''
    RegASN          = @{}
    RegOrg          = @{}
    RegCountry      = @{}
    RegMaxMindFailure = @{}
    Results         = @()
    Verdict         = ''
    VerdictTied     = @()
    Attention       = @()
    ChecksTotal     = 0
    ChecksNormal    = 0
    SelectedGroups  = @()
    SelectedChecks  = @()
    DebugLines      = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
}

function Show-Usage {
    @"
Использование: .\$SCRIPT_NAME [ПАРАМЕТРЫ]

Показывает, какую страну видят базы GeoIP, популярные платформы, CDN и AI-сервисы
для этого хоста по IPv4 и IPv6 (адаптация под PowerShell 5.1).

Параметры:
  -h, --help, help       Показать эту справку и выйти
  -v, --verbose          Выводить подробный лог каждого шага в stderr
  -d, --debug            Сохранить лог отладки в файл
  -j, --json             Вывести результат в формате JSON
  -g, --group ГРУППЫ     Проверить только указанные группы (через запятую или повторно):
                         $($SERVICE_GROUPS -join ', ') (по умолчанию: $ALL_GROUPS)
  -s, --service СЕРВИСЫ  Проверить только указанные сервисы (через запятую или повторно):
                         [ГРУППА/]СЕРВИС, список имён см. в --list-services
      --list-services    Показать список доступных сервисов и выйти
  -t, --timeout СЕК      Таймаут одного запроса в секундах (по умолчанию: $DEFAULT_TIMEOUT)
  -4, --ipv4             Проверять только IPv4
  -6, --ipv6             Проверять только IPv6
  -p, --proxy HOST:PORT  Отправлять запросы через SOCKS5-прокси (например, 127.0.0.1:2080)
  -i, --interface IFACE  Отправлять запросы через указанный сетевой интерфейс (IP или имя)
      --emoji            Показывать флаги стран и иконки групп
      --geoip-breakdown  Показать каждый GeoIP-сервис отдельно вместо общей сводки
      --no-attention     Скрыть карточку Attention (расхождения и ошибки)
      --youtube-lang RU  RUык интерфейса YouTube для проверки YouTube No Ads
                         (по умолчанию: $DEFAULT_YOUTUBE_LANG)

Примеры:
  .\$SCRIPT_NAME
  .\$SCRIPT_NAME -p 127.0.0.1:2080
  .\$SCRIPT_NAME -g ai,geoip --geoip-breakdown
  .\$SCRIPT_NAME -s youtube_no_ads --youtube-lang en -p 127.0.0.1:2080

Подробнее: $SCRIPT_URL
"@
}

function Write-ErrExit([string]$Message) {
    [Console]::Error.WriteLine("$($C_NO)Error:$($C_RESET) $Message")
    exit 1
}

function Write-WarnMsg([string]$Message) {
    [Console]::Error.WriteLine("$($C_WARN)Warning:$($C_RESET) $Message")
}

function Write-LogVerbose([string]$Message) {
    if ($State.Debug) {
        $State.DebugLines.Enqueue("[$(Get-Date -Format 'HH:mm:ss')] $Message")
    }
    if ($State.Verbose) {
        [Console]::Error.WriteLine("[$(Get-Date -Format 'HH:mm:ss')] $Message")
    }
}

function Parse-CliArgs([string[]]$CliArgs) {
    $i = 0
    while ($i -lt $CliArgs.Count) {
        $arg = $CliArgs[$i]
        $low = $arg.ToLowerInvariant()
        switch ($low) {
            { $_ -in '-h', '--help', '-help', 'help', '/?' } {
                Show-Usage
                exit 0
            }
            { $_ -in '-v', '--verbose', '-verbose' } {
                $State.Verbose = $true
                $i++
            }
            { $_ -in '-d', '--debug', '-debug' } {
                $State.Debug = $true
                $i++
            }
            { $_ -in '-y', '--yes', '-yes' } {
                $i++ # accepted for CLI compatibility
            }
            { $_ -in '-j', '--json', '-json' } {
                $State.JsonOutput = $true
                $i++
            }
            { $_ -in '-g', '--group', '-group' } {
                if ($i + 1 -ge $CliArgs.Count) { Write-ErrExit "option $arg requires a value" }
                foreach ($g in ($CliArgs[$i + 1] -split ',')) {
                    if ($g) { $State.RequestedGroups.Add($g) }
                }
                $i += 2
            }
            { $_ -in '-s', '--service', '-service' } {
                if ($i + 1 -ge $CliArgs.Count) { Write-ErrExit "option $arg requires a value" }
                foreach ($s in ($CliArgs[$i + 1] -split ',')) {
                    if ($s) { $State.RequestedServices.Add($s) }
                }
                $i += 2
            }
            { $_ -in '--list-services', '-listservices' } {
                $ALL_CHECKS | ForEach-Object { $_ }
                exit 0
            }
            { $_ -in '-t', '--timeout', '-timeout' } {
                if ($i + 1 -ge $CliArgs.Count) { Write-ErrExit "option $arg requires a value" }
                $val = 0
                if (-not [int]::TryParse($CliArgs[$i + 1], [ref]$val) -or $val -le 0) {
                    Write-ErrExit "invalid timeout: $($CliArgs[$i + 1])"
                }
                $State.Timeout = $val
                $i += 2
            }
            { $_ -in '-4', '--ipv4', '-ipv4' } {
                $State.IPv4Only = $true
                $i++
            }
            { $_ -in '-6', '--ipv6', '-ipv6' } {
                $State.IPv6Only = $true
                $i++
            }
            { $_ -in '-p', '--proxy', '-proxy' } {
                if ($i + 1 -ge $CliArgs.Count) { Write-ErrExit "option $arg requires a value" }
                $State.ProxyAddr = $CliArgs[$i + 1]
                $i += 2
            }
            { $_ -in '-i', '--interface', '-interface' } {
                if ($i + 1 -ge $CliArgs.Count) { Write-ErrExit "option $arg requires a value" }
                $State.InterfaceName = $CliArgs[$i + 1]
                $i += 2
            }
            { $_ -in '--emoji', '-emoji' } {
                $State.ShowEmoji = $true
                $State.CountryExtra = $FLAG_WIDTH
                $i++
            }
            { $_ -in '--geoip-breakdown', '-geoipbreakdown' } {
                $State.GeoipBreakdown = $true
                $i++
            }
            { $_ -in '--no-attention', '-noattention' } {
                $State.ShowAttention = $false
                $i++
            }
            { $_ -in '--youtube-lang', '-youtubelang' } {
                if ($i + 1 -ge $CliArgs.Count) { Write-ErrExit "option $arg requires a value" }
                $State.YouTubeLang = $CliArgs[$i + 1]
                $i += 2
            }
            default {
                Write-ErrExit "unknown option $arg"
            }
        }
    }
}

function Test-CliArgs {
    if ($State.IPv4Only -and $State.IPv6Only) {
        Write-ErrExit '--ipv4 and --ipv6 cannot be used together'
    }
    if ($State.ProxyAddr -and $State.ProxyAddr -notmatch '^([^:/\s]+|\[[0-9A-Fa-f:]+\]):[0-9]{1,5}$') {
        Write-ErrExit "invalid proxy address: $($State.ProxyAddr) (expected HOST:PORT)"
    }
    if ($State.YouTubeLang -notmatch '^[a-z]{2,3}(-[A-Za-z0-9]{2,4})?$') {
        Write-ErrExit "invalid YouTube language: $($State.YouTubeLang)"
    }
    if ($State.ProxyAddr -and ($State.IPv4Only -or $State.IPv6Only)) {
        Write-WarnMsg $PROXY_IGNORES_IP_VERSION_WARNING
        $State.IPv4Only = $false
        $State.IPv6Only = $false
    }
}

function Resolve-Selection {
    if ($State.RequestedGroups.Count -eq 0 -and $State.RequestedServices.Count -eq 0) {
        $State.SelectedGroups = @($SERVICE_GROUPS)
    } elseif ($State.RequestedGroups.Count -gt 0) {
        $groups = [System.Collections.Generic.List[string]]::new()
        foreach ($g in $State.RequestedGroups) {
            if ($g -eq $ALL_GROUPS) {
                $State.SelectedGroups = @($SERVICE_GROUPS)
                break
            }
            if ($g -notin $SERVICE_GROUPS) {
                Write-ErrExit "unknown group: $g (known: $($SERVICE_GROUPS -join ', '))"
            }
            if ($g -notin $groups) { $groups.Add($g) }
        }
        if ($State.SelectedGroups.Count -eq 0) {
            $State.SelectedGroups = @($groups)
        }
    }

    $checks = [System.Collections.Generic.List[string]]::new()
    foreach ($svc in $State.RequestedServices) {
        $norm = $svc.ToLowerInvariant().Replace('-', '_')
        if ($norm.Contains('/')) {
            if ($norm -notin $ALL_CHECKS) {
                Write-ErrExit "unknown service: $svc (see --list-services)"
            }
            if ($norm -notin $checks) { $checks.Add($norm) }
        } else {
            $matches = @($ALL_CHECKS | Where-Object { ($_ -split '/')[1] -eq $norm })
            if ($matches.Count -eq 0) {
                Write-ErrExit "unknown service: $svc (see --list-services)"
            }
            if ($matches.Count -gt 1) {
                Write-ErrExit "ambiguous service '$svc' (matches: $($matches -join ', '))"
            }
            if ($matches[0] -notin $checks) { $checks.Add($matches[0]) }
        }
    }
    $State.SelectedChecks = @($checks)
}

#endregion CLI & Options

#region Formatting Helpers

function Format-MaskedIPv4([string]$Ip) {
    $parts = $Ip.Split('.')
    if ($parts.Count -eq 4) { return "$($parts[0]).$($parts[1]).*.*" }
    return $Ip
}

function Format-MaskedIPv6([string]$Ip) {
    $head = $Ip
    $tail = ''
    if ($Ip.Contains('::')) {
        $idx = $Ip.IndexOf('::')
        $head = $Ip.Substring(0, $idx)
        $tail = $Ip.Substring($idx + 2)
    }
    $left = if ($head) { $head.Split(':') } else { @() }
    $right = if ($tail) { $tail.Split(':') } else { @() }
    $missing = 8 - $left.Count - $right.Count
    $groups = [System.Collections.Generic.List[string]]::new()
    foreach ($l in $left) { $groups.Add($l) }
    for ($k = 0; $k -lt $missing; $k++) { $groups.Add('0') }
    foreach ($r in $right) { $groups.Add($r) }
    return ($groups[0..2] -join ':') + '::'
}

function Get-VisibleLength([string]$Text) {
    if (-not $Text) { return 0 }
    $plain = [regex]::Replace($Text, "$([char]27)\[[0-9;]*m", '')
    # Count regional indicator pairs (flags) as width 2, emoji as width 2
    $si = [System.Globalization.StringInfo]::new($plain)
    $len = 0
    for ($i = 0; $i -lt $si.LengthInTextElements; $i++) {
        $elem = $si.SubstringByTextElements($i, 1)
        if ($elem.Length -gt 1) {
            $len += 2
        } else {
            $len += 1
        }
    }
    return $len
}

function Repeat-Char([string]$Ch, [int]$Count) {
    if ($Count -le 0) { return '' }
    return ($Ch * $Count)
}

function Pad-Visible([string]$Text, [int]$Width) {
    $vis = Get-VisibleLength $Text
    if ($vis -ge $Width) { return $Text }
    return $Text + (' ' * ($Width - $vis))
}

function Paint([string]$Color, [string]$Text) {
    if (-not $Color) { return $Text }
    return "$Color$Text$C_RESET"
}

function Pad-Cell([string]$Color, [string]$Text, [int]$Width) {
    return (Paint $Color (Pad-Visible $Text $Width))
}

function Format-Flag([string]$Country) {
    $c0 = [int][char]$Country[0] - 65 + 0x1F1E6
    $c1 = [int][char]$Country[1] - 65 + 0x1F1E6
    return ([char]::ConvertFromUtf32($c0) + [char]::ConvertFromUtf32($c1))
}

function Get-CountryLabel([string]$Country) {
    if (-not $State.ShowEmoji -or $Country -cnotmatch '^[A-Z]{2}$') {
        return $Country
    }
    return "$(Format-Flag $Country) $Country"
}

function Get-GroupLabel([string]$Title) {
    if (-not $State.ShowEmoji -or -not $Title -or -not $GROUP_EMOJI.ContainsKey($Title)) {
        return $Title
    }
    return "$($GROUP_EMOJI[$Title]) $Title"
}

function Test-VerdictCountry([string]$Country) {
    return ($Country -eq $State.Verdict) -or ($Country -in $State.VerdictTied)
}

function Format-CountryCell([string]$Country, [int]$Width) {
    if (-not $Country) {
        return (Paint $C_DIM (Pad-Visible $SYMBOL_UNKNOWN $Width))
    }
    $lbl = Get-CountryLabel $Country
    if (Test-VerdictCountry $Country) {
        return (Paint $C_VALUE (Pad-Visible $lbl $Width))
    }
    return (Paint $C_WARN (Pad-Visible $lbl $Width))
}

function Format-StatusCell([string]$Status, [int]$Width) {
    switch ($Status) {
        $STATUS_YES         { return (Paint $C_YES (Pad-Visible $SYMBOL_YES $Width)) }
        $STATUS_NO          { return (Paint $C_NO (Pad-Visible $SYMBOL_NO $Width)) }
        $STATUS_IPBLOCK     { return (Paint $C_NO (Pad-Visible $SYMBOL_IPBLOCK $Width)) }
        $STATUS_NONE        { return (Paint $C_DIM (Pad-Visible $SYMBOL_NONE $Width)) }
        $MAXMIND_LIMIT_CELL { return (Paint $C_DIM (Pad-Visible $MAXMIND_LIMIT_CELL $Width)) }
        default             { return (Paint $C_DIM (Pad-Visible $SYMBOL_UNKNOWN $Width)) }
    }
}

function Format-GridCell([string]$Value, [int]$Width) {
    if ($Value -cmatch '^[A-Z]{2}$') {
        return (Format-CountryCell $Value $Width)
    }
    return (Format-StatusCell $Value $Width)
}

#endregion Formatting Helpers

#region HTTP Worker ScriptBlock (Runs inside RunspacePool & Main Thread)

$HttpHelperScript = {
    param()

    function Invoke-CurlRaw {
        param(
            [string]$CurlExe,
            [string]$IpVersion,
            [string]$Url,
            [int]$Timeout,
            [string]$ProxyAddr,
            [string]$InterfaceName,
            [string]$WorkDir,
            [string[]]$ExtraArgs = @(),
            [string]$JsonBody = '',
            [string]$FormData = '',
            [string]$RequestMethod = ''
        )

        $id = [guid]::NewGuid().ToString('N')
        $bodyFile = Join-Path $WorkDir "body-$id.tmp"
        $payloadFile = ''

        $cArgs = [System.Collections.Generic.List[string]]::new()
        $cArgs.Add('--disable')
        $cArgs.Add('--silent')
        $cArgs.Add('--compressed')
        $cArgs.Add('--retry'); $cArgs.Add('1')
        $cArgs.Add('--retry-connrefused')
        $cArgs.Add('--max-time'); $cArgs.Add([string]$Timeout)
        $cArgs.Add('--retry-max-time'); $cArgs.Add([string]$Timeout)

        if ($ProxyAddr) {
            $cArgs.Add('--proxy'); $cArgs.Add("socks5h://$ProxyAddr")
        } elseif ($IpVersion -eq '4' -or $IpVersion -eq '6') {
            $cArgs.Add("-$IpVersion")
        }

        if ($InterfaceName) {
            $cArgs.Add('--interface'); $cArgs.Add($InterfaceName)
        }

        if ($RequestMethod) {
            $cArgs.Add('--request'); $cArgs.Add($RequestMethod)
        }

        if ($JsonBody) {
            $payloadFile = Join-Path $WorkDir "req-$id.json"
            [System.IO.File]::WriteAllText($payloadFile, $JsonBody, [System.Text.UTF8Encoding]::new($false))
            $cArgs.Add('--header'); $cArgs.Add('Content-Type: application/json')
            $cArgs.Add('--header'); $cArgs.Add('Accept: application/json')
            $cArgs.Add('--data-binary'); $cArgs.Add("@$payloadFile")
        } elseif ($FormData) {
            $cArgs.Add('--data'); $cArgs.Add($FormData)
        }

        foreach ($ea in $ExtraArgs) {
            $cArgs.Add($ea)
        }

        $cArgs.Add('--output'); $cArgs.Add($bodyFile)
        $cArgs.Add('--write-out'); $cArgs.Add("%{http_code}`n%{redirect_url}")
        $cArgs.Add($Url)

        $metaLines = & $CurlExe @cArgs 2>$null
        $curlExit = $LASTEXITCODE
        $metaText = ($metaLines -join "`n")
        $split = $metaText -split "`r?`n", 2
        $httpCode = 0
        $null = [int]::TryParse($split[0].Trim(), [ref]$httpCode)
        $redirectUrl = if ($split.Count -gt 1) { $split[1].Trim() } else { '' }

        $bodyText = ''
        if (Test-Path $bodyFile) {
            $bodyText = [System.IO.File]::ReadAllText($bodyFile, [System.Text.UTF8Encoding]::new($false))
            Remove-Item -LiteralPath $bodyFile -Force -ErrorAction SilentlyContinue
        }
        if ($payloadFile -and (Test-Path $payloadFile)) {
            Remove-Item -LiteralPath $payloadFile -Force -ErrorAction SilentlyContinue
        }

        return [pscustomobject]@{
            IpVersion   = $IpVersion
            HttpCode    = $httpCode
            RedirectUrl = $redirectUrl
            CurlExit    = $curlExit
            Body        = $bodyText
        }
    }

    function Invoke-CachedHttp {
        param(
            [hashtable]$Cache,
            [string]$CurlExe,
            [string]$IpVersion,
            [string]$Url,
            [int]$Timeout,
            [string]$ProxyAddr,
            [string]$InterfaceName,
            [string]$WorkDir,
            [string[]]$ExtraArgs = @(),
            [string]$JsonBody = '',
            [string]$FormData = '',
            [string]$RequestMethod = '',
            [bool]$SkipCache = $false
        )

        if (-not $SkipCache) {
            $cacheKey = "$IpVersion|$Url|$RequestMethod|$JsonBody|$FormData|$($ExtraArgs -join '|')"
            if ($Cache.ContainsKey($cacheKey)) {
                return $Cache[$cacheKey]
            }
        }

        $res = Invoke-CurlRaw -CurlExe $CurlExe -IpVersion $IpVersion -Url $Url -Timeout $Timeout `
            -ProxyAddr $ProxyAddr -InterfaceName $InterfaceName -WorkDir $WorkDir `
            -ExtraArgs $ExtraArgs -JsonBody $JsonBody -FormData $FormData -RequestMethod $RequestMethod

        if (-not $SkipCache) {
            $Cache[$cacheKey] = $res
        }
        return $res
    }

    function Get-HttpFailureReason($Resp) {
        if ($Resp.CurlExit -ne 0) {
            switch ($Resp.CurlExit) {
                6  { return 'DNS error' }
                7  { return 'connection failed' }
                28 { return 'timeout' }
                { $_ -in 35, 60 } { return 'TLS error' }
                97 { return 'proxy error' }
                default { return 'network error' }
            }
        }
        switch ($Resp.HttpCode) {
            403 { return 'access denied (403)' }
            429 { return 'rate limited (429)' }
            { $_ -ge 500 -and $_ -le 599 } { return "server error ($($Resp.HttpCode))" }
        }
        return ''
    }

    function Get-ResponseFailureReason($Resp) {
        $r = Get-HttpFailureReason $Resp
        if ($r) { return $r }
        return "unexpected response ($($Resp.HttpCode))"
    }

    function Test-NoIPv6($Resp, [string]$ProxyAddr) {
        if ($Resp.IpVersion -ne '6' -or $ProxyAddr) { return $false }
        return ($Resp.CurlExit -eq 6 -or $Resp.CurlExit -eq 7)
    }

    function Parse-JsonSafe([string]$Text) {
        if (-not $Text) { return $null }
        try {
            return ($Text | ConvertFrom-Json)
        } catch {
            return $null
        }
    }
}

. $HttpHelperScript

#endregion HTTP Worker ScriptBlock

#region Check Execution Worker

$CheckWorkerScript = {
    param(
        [string]$CheckId,
        [string]$IpVersion,
        [hashtable]$Ctx
    )

    . ([scriptblock]::Create($Ctx.HttpHelperCode))

    $cfg = $Ctx.Config
    $cache = $Ctx.Cache
    $curl = $Ctx.CurlExe
    $timeout = $Ctx.Timeout
    $proxy = $Ctx.ProxyAddr
    $iface = $Ctx.InterfaceName
    $workDir = $Ctx.WorkDir
    $extV4 = $Ctx.ExternalIPv4
    $extV6 = $Ctx.ExternalIPv6
    $ytLang = $Ctx.YouTubeLang
    $mmToken = $Ctx.MaxMindToken
    $mmTokenFail = $Ctx.MaxMindTokenFailure

    function Req([string]$IpVer, [string]$Url, [string[]]$Extra = @(), [string]$JsonBody = '', [string]$FormData = '', [string]$Method = '', [bool]$NoCache = $false) {
        return Invoke-CachedHttp -Cache $cache -CurlExe $curl -IpVersion $IpVer -Url $Url -Timeout $timeout `
            -ProxyAddr $proxy -InterfaceName $iface -WorkDir $workDir `
            -ExtraArgs $Extra -JsonBody $JsonBody -FormData $FormData -RequestMethod $Method -SkipCache $NoCache
    }

    function ExtIp([string]$Ver) {
        if ($Ver -eq '4') { return $extV4 }
        return $extV6
    }

    function MakeResult([string]$Group, [string]$Service, [string]$Ver, [string]$Country, [string]$Status, [string]$Reason) {
        return [pscustomobject]@{
            id         = ($CheckId -split '/')[1]
            group      = $Group
            service    = $Service
            ip_version = $Ver
            country    = $Country
            status     = $Status
            reason     = $Reason
        }
    }

    function CountryResult([string]$Group, [string]$Service, [string]$Ver, $Resp, [string]$Country) {
        if (Test-NoIPv6 $Resp $proxy) {
            return MakeResult $Group $Service $Ver '' 'none' 'no IPv6'
        }
        $r = Get-HttpFailureReason $Resp
        if ($r) {
            return MakeResult $Group $Service $Ver '' '' $r
        }
        $c = if ($Country) { $Country.Trim() } else { '' }
        if ($c -cnotmatch '^[A-Z]{2}$') {
            return MakeResult $Group $Service $Ver '' '' 'unexpected response'
        }
        return MakeResult $Group $Service $Ver $c 'yes' ''
    }

    function StatusResult([string]$Group, [string]$Service, [string]$Ver, $Resp, [string]$Status, [string]$OverrideReason = '') {
        if (Test-NoIPv6 $Resp $proxy) {
            return MakeResult $Group $Service $Ver '' 'none' 'no IPv6'
        }
        $r = if ($OverrideReason) { $OverrideReason } else { Get-HttpFailureReason $Resp }
        if ($Status) {
            return MakeResult $Group $Service $Ver '' $Status $r
        }
        if (-not $r) { $r = 'unexpected response' }
        return MakeResult $Group $Service $Ver '' '' $r
    }

    function EdgeResult([string]$Service, [string]$Ver, $Resp, [string]$Country, [string]$Iata, [string]$Node) {
        $res = CountryResult 'cdn' $Service $Ver $Resp $Country
        $res | Add-Member -NotePropertyName 'iata' -NotePropertyValue $Iata
        $res | Add-Member -NotePropertyName 'node' -NotePropertyValue $Node
        return $res
    }

    switch ($CheckId) {
        # --- PLATFORMS ---
        'platforms/google' {
            $r = Req $IpVersion $cfg.GOOGLE_URL @('--user-agent', $cfg.USER_AGENT)
            $c = if ($r.Body -match $cfg.GOOGLE_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            return CountryResult 'platforms' 'Google' $IpVersion $r $c
        }
        'platforms/youtube' {
            $r = Req $IpVersion $cfg.YOUTUBE_URL
            $body = $r.Body
            if ($body.StartsWith($cfg.YOUTUBE_JSON_PREFIX)) { $body = $body.Substring($cfg.YOUTUBE_JSON_PREFIX.Length) }
            $j = Parse-JsonSafe $body
            $c = ''
            try { $c = [string]$j[0][2][0][0][1] } catch {}
            return CountryResult 'platforms' 'YouTube' $IpVersion $r $c
        }
        'platforms/twitch' {
            $r = Req $IpVersion $cfg.TWITCH_URL @('--header', "Client-Id: $($cfg.TWITCH_CLIENT_ID)") $cfg.TWITCH_QUERY
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j[0].data.requestInfo.countryCode } catch {}
            return CountryResult 'platforms' 'Twitch' $IpVersion $r $c
        }
        'platforms/chatgpt' {
            $r = Req $IpVersion $cfg.CHATGPT_URL @('--header', "Statsig-Api-Key: $($cfg.CHATGPT_STATSIG_API_KEY)") '' '' 'POST'
            $c = if ($r.Body -match $cfg.CHATGPT_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            return CountryResult 'platforms' 'ChatGPT' $IpVersion $r $c
        }
        'platforms/claude' {
            $r = Req $IpVersion $cfg.CLAUDE_URL @('--user-agent', $cfg.CLAUDE_USER_AGENT, '--header', $cfg.CLAUDE_PLATFORM_HEADER)
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.statsig.user.country } catch {}
            return CountryResult 'platforms' 'Claude' $IpVersion $r $c
        }
        'platforms/netflix' {
            $r = Req $IpVersion $cfg.NETFLIX_URL
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.client.location.country } catch {}
            return CountryResult 'platforms' 'Netflix' $IpVersion $r $c
        }
        'platforms/spotify' {
            $r = Req $IpVersion $cfg.SPOTIFY_URL @('--header', "X-Client-Id: $($cfg.SPOTIFY_CLIENT_ID)")
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country } catch {}
            return CountryResult 'platforms' 'Spotify' $IpVersion $r $c
        }
        'platforms/reddit' {
            $r = Req $IpVersion $cfg.REDDIT_NOT_FOUND_URL @('--user-agent', $cfg.USER_AGENT)
            if ($r.HttpCode -eq 403) {
                return MakeResult 'platforms' 'Reddit' $IpVersion '' 'ipblock' (Get-HttpFailureReason $r)
            }
            $c = if ($r.Body -match $cfg.REDDIT_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            return CountryResult 'platforms' 'Reddit' $IpVersion $r $c
        }
        'platforms/disney_plus' {
            $r = Req $IpVersion $cfg.DISNEY_PLUS_URL @('--header', "Authorization: Bearer $($cfg.DISNEY_PLUS_API_KEY)") $cfg.DISNEY_PLUS_QUERY
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.extensions.sdk.session.location.countryCode } catch {}
            return CountryResult 'platforms' 'Disney+' $IpVersion $r $c
        }
        'platforms/tiktok' {
            $r = Req $IpVersion $cfg.TIKTOK_URL
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.body.appProps.region } catch {}
            return CountryResult 'platforms' 'TikTok' $IpVersion $r $c
        }
        'platforms/apple' {
            $r = Req $IpVersion $cfg.APPLE_URL
            return CountryResult 'platforms' 'Apple' $IpVersion $r $r.Body
        }
        'platforms/steam' {
            $r = Req $IpVersion $cfg.STEAM_URL @('--head')
            $c = if ($r.Body -match $cfg.STEAM_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            return CountryResult 'platforms' 'Steam' $IpVersion $r $c
        }
        'platforms/microsoft' {
            $r = Req $IpVersion $cfg.MICROSOFT_URL
            $c = if ($r.Body -match $cfg.MICROSOFT_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            return CountryResult 'platforms' 'Microsoft' $IpVersion $r $c
        }
        'platforms/ookla' {
            $r = Req $IpVersion $cfg.OOKLA_URL
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.location.countryCode } catch {}
            return CountryResult 'platforms' 'Ookla' $IpVersion $r $c
        }
        'platforms/jetbrains' {
            $r = Req $IpVersion $cfg.JETBRAINS_URL
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.code } catch {}
            return CountryResult 'platforms' 'JetBrains' $IpVersion $r $c
        }
        'platforms/playstation' {
            $r = Req $IpVersion $cfg.PLAYSTATION_URL @('--head')
            $c = if ($r.Body -match $cfg.PLAYSTATION_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            return CountryResult 'platforms' 'PlayStation' $IpVersion $r $c
        }

        # --- CDN ---
        'cdn/cloudflare' {
            $r = Req $IpVersion $cfg.CLOUDFLARE_SPEED_META_URL @('--header', "Referer: $($cfg.CLOUDFLARE_SPEED_REFERER)")
            $j = Parse-JsonSafe $r.Body
            $c = ''; $iata = ''
            try { $c = [string]$j.colo.cca2 } catch {}
            try { $iata = [string]$j.colo.iata } catch {}
            return EdgeResult 'Cloudflare' $IpVersion $r $c $iata ''
        }
        'cdn/youtube' {
            $r = Req $IpVersion $cfg.YOUTUBE_CDN_MAPPING_URL
            $node = ''; $iata = ''; $c = ''
            if ($r.Body -match $cfg.YOUTUBE_CDN_NODE_PATTERN) { $node = $Matches[1] }
            if ($node -match '^([a-z]{3})[0-9]' -or $node -match '^[a-z]+-([a-z]{3})[0-9]' -or $node -match '^[a-z]{2}([a-z]{3})[a-z]-[a-z0-9]+$') {
                $iata = $Matches[1].ToUpperInvariant()
            }
            if ($iata) {
                $ar = Req '4' $cfg.AIRPORT_CODES_URL @('--header', "APC-Auth: $($cfg.AIRPORT_CODES_KEY)", '--header', "Referer: $($cfg.AIRPORT_CODES_REFERER)") '' "iata=$iata"
                $aj = Parse-JsonSafe $ar.Body
                try { $c = [string]$aj.airport.country.iso } catch {}
            }
            return EdgeResult 'YouTube' $IpVersion $r $c $iata $node
        }
        'cdn/netflix' {
            $r = Req $IpVersion $cfg.NETFLIX_URL
            $j = Parse-JsonSafe $r.Body
            $node = ''; $iata = ''; $c = ''; $tUrl = ''
            try { $tUrl = [string]$j.targets[0].url } catch {}
            if ($tUrl -match '^https://ipv[46]-([a-z0-9]+-([a-z]{3})[0-9]+[a-z0-9-]*)\.') {
                $node = $Matches[1]
                $iata = $Matches[2].ToUpperInvariant()
            }
            try { $c = [string]$j.targets[0].location.country } catch {}
            return EdgeResult 'Netflix' $IpVersion $r $c $iata $node
        }

        # --- AVAILABILITY ---
        'availability/youtube_premium' {
            $r = Req $IpVersion $cfg.YOUTUBE_INNERTUBE_BROWSE_URL @() $cfg.YOUTUBE_PREMIUM_QUERY
            $st = ''
            if ($r.HttpCode -eq 200) {
                if ($r.Body.Contains($cfg.YOUTUBE_PREMIUM_PURCHASE_MARKER)) { $st = 'yes' } else { $st = 'no' }
            }
            return StatusResult 'availability' 'YouTube Premium' $IpVersion $r $st
        }
        'availability/youtube_no_ads' {
            $svcName = "$($cfg.YOUTUBE_NO_ADS_SERVICE_PREFIX) $($ytLang.ToUpperInvariant())"
            $cookieJar0 = Join-Path $workDir "yt-cookies-$IpVersion-0.txt"
            $viewerCookie = "$($cfg.YOUTUBE_VIEWER_COOKIE_PREFIX)$ytLang"
            $acceptLang = "Accept-Language: $ytLang"
            $null = Req $IpVersion $cfg.YOUTUBE_WATCH_URL @('--user-agent', $cfg.USER_AGENT, '--header', $viewerCookie, '--header', $acceptLang, '--cookie-jar', $cookieJar0) '' '' '' $true
            $st = ''
            $lastResp = $null
            $prevJar = $cookieJar0
            for ($load = 1; $load -le $cfg.YOUTUBE_AD_PROBE_LOADS; $load++) {
                $nextJar = Join-Path $workDir "yt-cookies-$IpVersion-$load.txt"
                $lastResp = Req $IpVersion $cfg.YOUTUBE_WATCH_URL @('--user-agent', $cfg.USER_AGENT, '--header', $viewerCookie, '--header', $acceptLang, '--cookie', $prevJar, '--cookie-jar', $nextJar) '' '' '' $true
                $prevJar = $nextJar
                if ($lastResp.HttpCode -eq 200 -and $lastResp.Body.Contains($cfg.YOUTUBE_PLAYER_RESPONSE_MARKER)) {
                    if ($lastResp.Body.Contains($cfg.YOUTUBE_VIDEO_AD_MARKER)) { $st = 'no' } else { $st = 'yes' }
                } else {
                    $st = ''
                }
                if ($st -ne 'yes') { break }
            }
            if ($st -eq 'no') {
                return MakeResult 'availability' $svcName $IpVersion '' 'no' 'video ads'
            }
            return StatusResult 'availability' $svcName $IpVersion $lastResp $st
        }
        'availability/google_search' {
            $r = Req $IpVersion $cfg.GOOGLE_SEARCH_URL @('--user-agent', $cfg.USER_AGENT, '--header', $cfg.GOOGLE_SOCS_COOKIE, '--header', $cfg.ACCEPT_LANGUAGE_ENGLISH)
            if ($r.RedirectUrl.Contains($cfg.GOOGLE_SEARCH_CAPTCHA_PATH) -or $r.HttpCode -eq 429) {
                return MakeResult 'availability' 'Google Search' $IpVersion '' 'ipblock' 'captcha'
            }
            $st = ''
            if ($r.HttpCode -eq 200 -and $r.Body.Contains($cfg.GOOGLE_SEARCH_NO_JS_MARKER)) { $st = 'yes' }
            return StatusResult 'availability' 'Google Search' $IpVersion $r $st
        }
        'availability/spotify_signup' {
            $r = Req $IpVersion $cfg.SPOTIFY_URL @('--header', "X-Client-Id: $($cfg.SPOTIFY_CLIENT_ID)")
            $j = Parse-JsonSafe $r.Body
            $st = ''
            if ($j) {
                if ([string]$j.status -match '^(120|320)$') {
                    $st = 'no'
                } elseif ($j.is_country_launched -eq $true) {
                    $st = 'yes'
                } elseif ($j.is_country_launched -eq $false) {
                    $st = 'no'
                }
            }
            return StatusResult 'availability' 'Spotify Signup' $IpVersion $r $st
        }
        'availability/disney_plus' {
            $r = Req $IpVersion $cfg.DISNEY_PLUS_URL @('--header', "Authorization: Bearer $($cfg.DISNEY_PLUS_API_KEY)") $cfg.DISNEY_PLUS_QUERY
            $j = Parse-JsonSafe $r.Body
            $st = ''
            if ($j) {
                try {
                    if ($j.extensions.sdk.session.inSupportedLocation -eq $true) { $st = 'yes' }
                    elseif ($j.extensions.sdk.session.inSupportedLocation -eq $false) { $st = 'no' }
                } catch {}
                if (-not $st) {
                    try {
                        if ([string]$j.errors[0].message -like "*$($cfg.DISNEY_PLUS_FORBIDDEN_MARKER)*") { $st = 'no' }
                    } catch {}
                }
            }
            return StatusResult 'availability' 'Disney+' $IpVersion $r $st
        }
        'availability/reddit_guest' {
            $r = Req $IpVersion $cfg.REDDIT_GUEST_URL @('--user-agent', $cfg.USER_AGENT)
            $st = switch ($r.HttpCode) { 200 { 'yes' } 403 { 'ipblock' } default { '' } }
            return StatusResult 'availability' 'Reddit Guest' $IpVersion $r $st
        }

        # --- AI ---
        { $_ -in 'ai/gemini_web', 'ai/gemini_api' } {
            $isWeb = ($_ -eq 'ai/gemini_web')
            $svcName = if ($isWeb) { 'Gemini Web' } else { 'Gemini API' }
            $regUrl = if ($isWeb) { $cfg.GEMINI_WEB_REGIONS_URL } else { $cfg.GEMINI_API_REGIONS_URL }
            $rReg = Req $IpVersion $regUrl
            $regions = [System.Collections.Generic.List[string]]::new()
            if ($isWeb) {
                $parts = $rReg.Body -split 'Supported countries &amp; territories', 2
                if ($parts.Count -eq 2) {
                    foreach ($m in [regex]::Matches($parts[1], '<li>([^<]+)</li>')) {
                        $txt = [regex]::Replace($m.Groups[1].Value, '&[a-z]+;', ' ').Trim()
                        if ($txt) { $regions.Add($txt) }
                    }
                }
            } else {
                foreach ($line in ($rReg.Body -split "`r?`n")) {
                    if ($line.StartsWith('* ')) { $regions.Add($line.Substring(2).Trim()) }
                }
            }
            if ($regions.Count -eq 0) {
                return StatusResult 'ai' $svcName $IpVersion $rReg ''
            }
            $rG = Req $IpVersion $cfg.GOOGLE_URL @('--user-agent', $cfg.USER_AGENT)
            $c = if ($rG.Body -match $cfg.GOOGLE_COUNTRY_PATTERN) { $Matches[1] } else { '' }
            if ($c -notmatch '^[A-Z]{2}$') {
                return StatusResult 'ai' $svcName $IpVersion $rG ''
            }
            $rCldr = Req $IpVersion $cfg.CLDR_TERRITORIES_URL
            $cldr = Parse-JsonSafe $rCldr.Body
            $st = ''
            if ($cldr) {
                $stop = @('the', 'of', 'and', 'republic', 'island', 'islands', 'saint', 'st')
                $getWords = {
                    param([string]$s)
                    $tokens = [regex]::Split($s.ToLowerInvariant(), '[^\p{L}]+') | Where-Object { $_ -and ($_ -notin $stop) } | Select-Object -Unique
                    return ($tokens -join '|')
                }
                $regWordSets = @($regions | ForEach-Object { & $getWords $_ })
                $terrProps = $cldr.main.en.localeDisplayNames.territories.PSObject.Properties | Where-Object { $_.Name.StartsWith($c) }
                $candNames = [System.Collections.Generic.List[string]]::new()
                foreach ($p in $terrProps) { $candNames.Add([string]$p.Value) }
                $extraMap = @{ 'CD' = 'Democratic Republic of the Congo'; 'MO' = 'Macau'; 'UM' = 'United States Minor Outlying Islands' }
                if ($extraMap.ContainsKey($c)) { $candNames.Add($extraMap[$c]) }
                $matched = $false
                foreach ($cn in $candNames) {
                    $w = & $getWords $cn
                    if ($w -and ($w -in $regWordSets)) { $matched = $true; break }
                }
                $st = if ($matched) { 'yes' } else { 'no' }
            }
            return StatusResult 'ai' $svcName $IpVersion $rCldr $st
        }
        'ai/openai_api' {
            $r = Req $IpVersion $cfg.OPENAI_API_URL
            $st = if ($r.HttpCode -eq 401) { 'yes' } elseif ($r.HttpCode -eq 403) { if ($r.Body.Contains($cfg.OPENAI_API_REGION_BLOCKED_MARKER)) { 'no' } else { 'ipblock' } } else { '' }
            return StatusResult 'ai' 'OpenAI API' $IpVersion $r $st
        }
        'ai/anthropic_api' {
            $r = Req $IpVersion $cfg.ANTHROPIC_API_URL
            $st = if ($r.HttpCode -eq 401) { 'yes' } elseif ($r.HttpCode -eq 403) { if ($r.Body.Contains($cfg.ANTHROPIC_API_REGION_BLOCKED_MARKER)) { 'no' } else { 'ipblock' } } else { '' }
            return StatusResult 'ai' 'Anthropic API' $IpVersion $r $st
        }
        'ai/grok_api' {
            $r = Req $IpVersion $cfg.GROK_API_URL
            $st = if ($r.HttpCode -eq 401) { 'yes' } elseif ($r.HttpCode -eq 403) { if ($r.Body.Contains($cfg.GROK_API_REGION_BLOCKED_MARKER)) { 'no' } else { 'ipblock' } } else { '' }
            return StatusResult 'ai' 'Grok API' $IpVersion $r $st
        }
        'ai/qwen_api'        { $r = Req $IpVersion $cfg.QWEN_API_URL;        return StatusResult 'ai' 'Qwen API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/qwen_cn_api'     { $r = Req $IpVersion $cfg.QWEN_CN_API_URL;     return StatusResult 'ai' 'Qwen CN API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/kimi_api'        { $r = Req $IpVersion $cfg.KIMI_API_URL;        return StatusResult 'ai' 'Kimi API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/kimi_cn_api'     { $r = Req $IpVersion $cfg.KIMI_CN_API_URL;     return StatusResult 'ai' 'Kimi CN API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/glm_api'         { $r = Req $IpVersion $cfg.GLM_API_URL;         return StatusResult 'ai' 'GLM API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/glm_cn_api'      { $r = Req $IpVersion $cfg.GLM_CN_API_URL;      return StatusResult 'ai' 'GLM CN API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/minimax_api'     { $r = Req $IpVersion $cfg.MINIMAX_API_URL;     return StatusResult 'ai' 'MiniMax API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/minimax_cn_api'  { $r = Req $IpVersion $cfg.MINIMAX_CN_API_URL;  return StatusResult 'ai' 'MiniMax CN API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/doubao_api'      { $r = Req $IpVersion $cfg.DOUBAO_API_URL;      return StatusResult 'ai' 'Doubao API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/siliconflow_api' { $r = Req $IpVersion $cfg.SILICONFLOW_API_URL; return StatusResult 'ai' 'SiliconFlow API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }
        'ai/deepseek_api'    { $r = Req $IpVersion $cfg.DEEPSEEK_API_URL;    return StatusResult 'ai' 'DeepSeek API' $IpVersion $r $(if ($r.HttpCode -eq 401) { 'yes' } else { '' }) }

        # --- GEOIP ---
        'geoip/maxmind' {
            if (-not $mmToken) {
                $reason = if ($mmTokenFail) { "no demo token: $mmTokenFail" } else { 'no demo token' }
                return MakeResult 'geoip' 'MaxMind' $IpVersion '' '' $reason
            }
            $ip = ExtIp $IpVersion
            $r = Req $IpVersion "$($cfg.MAXMIND_CITY_URL)/$($ip)?demo=1" @('--header', "Authorization: Bearer $mmToken")
            if ($r.HttpCode -eq 402 -and -not $proxy) {
                $other = if ($IpVersion -eq '4') { '6' } else { '4' }
                if (ExtIp $other) {
                    $r = Req $other "$($cfg.MAXMIND_CITY_URL)/$($ip)?demo=1" @('--header', "Authorization: Bearer $mmToken")
                }
            }
            $fail = Get-HttpFailureReason $r
            if (-not $fail -and $r.HttpCode -ne 200) {
                $fail = if ($r.HttpCode -eq 402) { 'daily limit used up' } else { "unexpected response ($($r.HttpCode))" }
            }
            if ($fail) {
                return MakeResult 'geoip' 'MaxMind' $IpVersion '' '' $fail
            }
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country.iso_code } catch {}
            return CountryResult 'geoip' 'MaxMind' $IpVersion $r $c
        }
        'geoip/ripe' {
            $r = Req $IpVersion "$($cfg.RIPE_RDAP_IP_URL)/$(ExtIp $IpVersion)" @('--location')
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country } catch {}
            return CountryResult 'geoip' 'RIPE' $IpVersion $r $c
        }
        'geoip/ipinfo_io' {
            $baseUrl = if ($IpVersion -eq '4') { $cfg.IPINFO_IPV4_URL } else { $cfg.IPINFO_IPV6_URL }
            $r = Req $IpVersion "$baseUrl/$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.data.country } catch {}
            return CountryResult 'geoip' 'ipinfo.io' $IpVersion $r $c
        }
        'geoip/cloudflare' {
            $r = Req $IpVersion $cfg.CLOUDFLARE_TRACE_URL
            $usedVer = ''
            if ($r.Body -match '(?m)^ip=([^\r\n]+)$') {
                $seenIp = $Matches[1].Trim()
                if ($seenIp -eq $extV4) { $usedVer = '4' }
                elseif ($seenIp -eq $extV6) { $usedVer = '6' }
            }
            if ($proxy -and $usedVer -and $usedVer -ne $IpVersion) {
                return MakeResult 'geoip' 'Cloudflare' $IpVersion '' 'none' "proxy picked IPv$usedVer"
            }
            $c = if ($r.Body -match '(?m)^loc=([A-Z]{2})$') { $Matches[1] } else { '' }
            return CountryResult 'geoip' 'Cloudflare' $IpVersion $r $c
        }
        'geoip/ipregistry_co' {
            $r = Req $IpVersion "$($cfg.IPREGISTRY_URL)/$(ExtIp $IpVersion)?hostname=true&key=$($cfg.IPREGISTRY_KEY)" @('--header', "Origin: $($cfg.IPREGISTRY_ORIGIN)")
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.location.country.code } catch {}
            return CountryResult 'geoip' 'ipregistry.co' $IpVersion $r $c
        }
        'geoip/ipapi_co' {
            $r = Req $IpVersion "$($cfg.IPAPI_CO_URL)/$(ExtIp $IpVersion)/json" @('--header', "Referer: $($cfg.IPAPI_CO_REFERER)")
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country } catch {}
            return CountryResult 'geoip' 'ipapi.co' $IpVersion $r $c
        }
        'geoip/ifconfig_co' {
            $r = Req $IpVersion "$($cfg.IFCONFIG_CO_URL)?ip=$(ExtIp $IpVersion)"
            return CountryResult 'geoip' 'ifconfig.co' $IpVersion $r $r.Body
        }
        'geoip/ip2location_io' {
            $r = Req $IpVersion "$($cfg.IP2LOCATION_IO_URL)?ip=$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country_code } catch {}
            return CountryResult 'geoip' 'ip2location.io' $IpVersion $r $c
        }
        'geoip/country_is' {
            $r = Req $IpVersion "$($cfg.COUNTRY_IS_URL)/$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country } catch {}
            return CountryResult 'geoip' 'country.is' $IpVersion $r $c
        }
        'geoip/geoapify_com' {
            $r = Req $IpVersion "$($cfg.GEOAPIFY_URL)?ip=$(ExtIp $IpVersion)&apiKey=$($cfg.GEOAPIFY_KEY)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country.iso_code } catch {}
            return CountryResult 'geoip' 'geoapify.com' $IpVersion $r $c
        }
        'geoip/geojs_io' {
            $r = Req $IpVersion "$($cfg.GEOJS_URL)?ip=$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j[0].country } catch {}
            return CountryResult 'geoip' 'geojs.io' $IpVersion $r $c
        }
        'geoip/ipbase_com' {
            $r = Req $IpVersion "$($cfg.IPBASE_URL)?ip=$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.data.location.country.alpha2 } catch {}
            return CountryResult 'geoip' 'ipbase.com' $IpVersion $r $c
        }
        'geoip/ipquery_io' {
            $r = Req $IpVersion "$($cfg.IPQUERY_URL)/$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.location.country_code } catch {}
            return CountryResult 'geoip' 'ipquery.io' $IpVersion $r $c
        }
        'geoip/ipwho_is' {
            $r = Req $IpVersion "$($cfg.IPWHO_URL)/$(ExtIp $IpVersion)"
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.country_code } catch {}
            return CountryResult 'geoip' 'ipwho.is' $IpVersion $r $c
        }
        'geoip/ip_api_com' {
            $r = Req '4' "$($cfg.IP_API_URL)/$(ExtIp $IpVersion)?fields=countryCode" @('--header', "Origin: $($cfg.IP_API_ORIGIN)")
            $j = Parse-JsonSafe $r.Body
            $c = ''
            try { $c = [string]$j.countryCode } catch {}
            return CountryResult 'geoip' 'ip-api.com' $IpVersion $r $c
        }
    }
}

#endregion Check Execution Worker

#region IP Discovery & Registration

function Test-IpAddress([string]$IpVersion, [string]$Ip) {
    if (-not $Ip) { return $false }
    $addr = $null
    if (-not [System.Net.IPAddress]::TryParse($Ip.Trim(), [ref]$addr)) { return $false }
    if ($IpVersion -eq '4') { return ($addr.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) }
    return ($addr.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6)
}

function Find-ExternalIp([string]$IpVersion, [string]$CurlExe) {
    $urls = if ($IpVersion -eq '4') { $IPV4_IDENTITY_URLS } else { $IPV6_IDENTITY_URLS }
    $pool = [runspacefactory]::CreateRunspacePool(1, $urls.Count)
    $pool.Open()
    $tasks = @()
    try {
        foreach ($u in $urls) {
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            $null = $ps.AddScript({
                param($CurlExe, $IpVer, $Url, $Timeout, $ProxyAddr, $InterfaceName, $HelperCode)
                . ([scriptblock]::Create($HelperCode))
                $r = Invoke-CurlRaw -CurlExe $CurlExe -IpVersion $IpVer -Url $Url -Timeout $Timeout `
                    -ProxyAddr $ProxyAddr -InterfaceName $InterfaceName -WorkDir $env:TEMP
                return $r.Body.Trim()
            }).AddArgument($CurlExe).AddArgument($IpVersion).AddArgument($u).AddArgument($State.Timeout).AddArgument($State.ProxyAddr).AddArgument($State.InterfaceName).AddArgument($HttpHelperScript.ToString())
            $tasks += [pscustomobject]@{ Ps = $ps; Handle = $ps.BeginInvoke(); Done = $false }
        }

        while ($true) {
            $anyRunning = $false
            foreach ($t in $tasks) {
                if (-not $t.Done -and $t.Handle.IsCompleted) {
                    $t.Done = $true
                    try {
                        $out = $t.Ps.EndInvoke($t.Handle)
                        $cand = ($out | Select-Object -First 1)
                        if (Test-IpAddress $IpVersion $cand) {
                            return $cand.Trim()
                        }
                    } catch {}
                }
                if (-not $t.Done) { $anyRunning = $true }
            }
            if (-not $anyRunning) { break }
            Start-Sleep -Milliseconds 50
        }
    } finally {
        foreach ($t in $tasks) { $t.Ps.Dispose() }
        $pool.Close()
        $pool.Dispose()
    }
    return ''
}

function Invoke-IpDiscovery([string]$CurlExe) {
    $checkV4 = -not $State.IPv6Only
    $checkV6 = -not $State.IPv4Only

    if (-not $State.ProxyAddr -and -not $State.InterfaceName) {
        try {
            $v4Route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $v4Route) { $checkV4 = $false }
            $v6Route = Get-NetRoute -DestinationPrefix '::/0' -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $v6Route) { $checkV6 = $false }
        } catch {}
    }

    if ($checkV4) {
        $State.ExternalIPv4 = Find-ExternalIp '4' $CurlExe
        Write-LogVerbose "External IPv4: $($State.ExternalIPv4)"
    }
    if ($checkV6) {
        $State.ExternalIPv6 = Find-ExternalIp '6' $CurlExe
        Write-LogVerbose "External IPv6: $($State.ExternalIPv6)"
    }
    if (-not $State.ExternalIPv4 -and -not $State.ExternalIPv6) {
        Write-ErrExit 'could not detect an external IPv4 or IPv6 address'
    }
}

function Invoke-RegistrationLookup([string]$CurlExe, [hashtable]$HttpCache) {
    # Fetch MaxMind demo token
    $cookieJar = Join-Path $State.WorkDir 'maxmind-cookies.txt'
    $rDemo = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion '' -Url $CONFIG.MAXMIND_DEMO_PAGE_URL `
        -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir `
        -ExtraArgs @('--cookie-jar', $cookieJar) -SkipCache $true
    if ($rDemo.Body -match $CONFIG.MAXMIND_CSRF_PATTERN) {
        $csrf = $Matches[1]
        $rTok = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion '' -Url $CONFIG.MAXMIND_TOKEN_URL `
            -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir `
            -ExtraArgs @('--cookie', $cookieJar, '--header', "X-CSRF-Token: $csrf") -RequestMethod 'POST' -SkipCache $true
        if ($rTok.HttpCode -eq 201) {
            $tj = Parse-JsonSafe $rTok.Body
            if ($tj -and $tj.token) { $State.MaxMindToken = [string]$tj.token }
        } else {
            $State.MaxMindTokenFailure = Get-ResponseFailureReason $rTok
        }
    } else {
        $State.MaxMindTokenFailure = Get-ResponseFailureReason $rDemo
    }

    foreach ($ver in @('4', '6')) {
        $ip = if ($ver -eq '4') { $State.ExternalIPv4 } else { $State.ExternalIPv6 }
        if (-not $ip) { continue }

        # RIPE country
        $rCountry = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion $ver `
            -Url "$($CONFIG.RIPESTAT_RIR_STATS_COUNTRY_URL)?resource=$ip" `
            -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir
        $jc = Parse-JsonSafe $rCountry.Body
        try { $State.RegCountry[$ver] = [string]$jc.data.located_resources[0].location } catch { $State.RegCountry[$ver] = '' }

        # MaxMind ASN/Org, fallback to RIPE
        $mmOk = $false
        if ($State.MaxMindToken) {
            $rMm = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion $ver `
                -Url "$($CONFIG.MAXMIND_CITY_URL)/$($ip)?demo=1" `
                -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir `
                -ExtraArgs @('--header', "Authorization: Bearer $($State.MaxMindToken)")
            if ($rMm.HttpCode -eq 402 -and -not $State.ProxyAddr) {
                $other = if ($ver -eq '4') { '6' } else { '4' }
                $otherIp = if ($other -eq '4') { $State.ExternalIPv4 } else { $State.ExternalIPv6 }
                if ($otherIp) {
                    $rMm = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion $other `
                        -Url "$($CONFIG.MAXMIND_CITY_URL)/$($ip)?demo=1" `
                        -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir `
                        -ExtraArgs @('--header', "Authorization: Bearer $($State.MaxMindToken)")
                }
            }
            $fail = Get-HttpFailureReason $rMm
            if (-not $fail -and $rMm.HttpCode -ne 200) {
                $fail = if ($rMm.HttpCode -eq 402) { $REASON_DAILY_LIMIT } else { "unexpected response ($($rMm.HttpCode))" }
            }
            if ($fail) {
                $State.RegMaxMindFailure[$ver] = $fail
            } else {
                $jm = Parse-JsonSafe $rMm.Body
                try { $State.RegASN[$ver] = [string]$jm.traits.autonomous_system_number } catch {}
                try { $State.RegOrg[$ver] = [string]$jm.traits.autonomous_system_organization } catch {}
                $mmOk = $true
            }
        } else {
            $State.RegMaxMindFailure[$ver] = if ($State.MaxMindTokenFailure) { "no demo token: $($State.MaxMindTokenFailure)" } else { 'no demo token' }
        }

        if (-not $mmOk) {
            $rRipe = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion $ver `
                -Url "$($CONFIG.RIPESTAT_PREFIX_OVERVIEW_URL)?resource=$ip" `
                -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir
            $jr = Parse-JsonSafe $rRipe.Body
            try { $State.RegASN[$ver] = [string]$jr.data.asns[0].asn } catch {}
            try {
                $holder = [string]$jr.data.asns[0].holder
                $State.RegOrg[$ver] = [regex]::Replace($holder, '^\S+ (- )?', '')
            } catch {}
        }
    }
}

#endregion IP Discovery & Registration

#region Analysis (Verdict, Attention, Counts)

function Test-DualStack {
    return ([bool]$State.ExternalIPv4 -and [bool]$State.ExternalIPv6)
}

function Test-CheckedOnce([string]$Group) {
    return ([bool]$State.ProxyAddr -and $Group -ne 'geoip' -and (Test-DualStack))
}

function Test-ProtocolColumns([string]$Group) {
    return ((Test-DualStack) -and -not (Test-CheckedOnce $Group))
}

function Get-FirstIpVersion {
    if ($State.ExternalIPv4) { return '4' }
    return '6'
}

function Compute-Verdict {
    $relevant = @($State.Results | Where-Object { $_.status -eq $STATUS_YES -and ($_.group -eq 'platforms' -or $_.group -eq 'geoip') -and $_.country })
    if ($relevant.Count -eq 0) {
        $State.Verdict = ''
        $State.VerdictTied = @()
        return
    }
    $byGroup = $relevant | Group-Object -Property group
    $commonTotal = 1
    foreach ($g in $byGroup) { $commonTotal *= $g.Count }

    $weights = @{}
    foreach ($g in $byGroup) {
        $scale = $commonTotal / $g.Count
        foreach ($cGroup in ($g.Group | Group-Object -Property country)) {
            $c = $cGroup.Name
            if (-not $weights.ContainsKey($c)) { $weights[$c] = 0.0 }
            $weights[$c] += ($cGroup.Count * $scale)
        }
    }
    $maxW = ($weights.Values | Measure-Object -Maximum).Maximum
    $leaders = @($weights.Keys | Where-Object { [math]::Abs($weights[$_] - $maxW) -lt 0.0001 } | Sort-Object)
    if ($leaders.Count -gt 1) {
        $State.Verdict = ''
        $State.VerdictTied = $leaders
    } else {
        $State.Verdict = $leaders[0]
        $State.VerdictTied = @()
    }
}

function Test-IsFailed($Row) {
    if ($Row.group -eq 'cdn' -or $Row.status -eq $STATUS_NONE -or $Row.reason -eq $REASON_DAILY_LIMIT -or $Row.reason -eq $REASON_VIDEO_ADS) {
        return $false
    }
    if (-not $Row.status) { return $true }
    if ($Row.group -eq 'geoip') { return $false }
    if ($Row.country) {
        return ([bool]$State.Verdict -and $Row.country -ne $State.Verdict)
    }
    return ($Row.status -ne $STATUS_YES)
}

function Compute-AttentionAndCounts {
    # Attention
    $indexed = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $State.Results.Count; $i++) {
        $r = $State.Results[$i]
        if ((Test-IsFailed $r) -and (-not $r.status -or -not $r.country -or ($r.country -and $State.Verdict -and $r.country -ne $State.Verdict))) {
            $reason = if ($r.status -eq $STATUS_YES) { $REASON_DIFFERENT_COUNTRY } else { $r.reason }
            $indexed.Add([pscustomobject]@{
                order      = $i
                group      = $r.group
                service    = $r.service
                ip_version = $r.ip_version
                country    = $r.country
                status     = $r.status
                reason     = $reason
            })
        }
    }

    # Merge IPv4 + IPv6 for same service/outcome -> 'both'
    $merged = [System.Collections.Generic.List[object]]::new()
    $bySvc = $indexed | Group-Object -Property { "$($_.group)|$($_.service)|$($_.country)|$($_.status)|$($_.reason)" }
    foreach ($g in $bySvc) {
        $first = ($g.Group | Sort-Object order | Select-Object -First 1)
        $ipVer = if ($g.Count -eq 2) { $BOTH_IP_VERSION } else { $first.ip_version }
        $merged.Add([pscustomobject]@{
            order      = $first.order
            service    = $first.service
            ip_version = $ipVer
            country    = $first.country
            status     = $first.status
            reason     = $first.reason
        })
    }

    # Collapse >= 3 services with identical issue
    $collapsed = [System.Collections.Generic.List[object]]::new()
    $byIssue = $merged | Group-Object -Property { "$($_.country)|$($_.status)|$($_.reason)|$($_.ip_version)" }
    foreach ($g in $byIssue) {
        $sorted = @($g.Group | Sort-Object order)
        if ($sorted.Count -ge $ATTENTION_COLLAPSE_MIN) {
            $collapsed.Add([pscustomobject]@{
                is_collapsed = $true
                severity     = if ($sorted[0].country) { 0 } else { 1 }
                order        = $sorted[0].order
                services     = @($sorted | ForEach-Object { $_.service })
                ip_version   = $sorted[0].ip_version
                country      = $sorted[0].country
                status       = $sorted[0].status
                reason       = $sorted[0].reason
            })
        } else {
            foreach ($item in $sorted) {
                $collapsed.Add([pscustomobject]@{
                    is_collapsed = $false
                    severity     = if ($item.country) { 0 } else { 1 }
                    order        = $item.order
                    services     = @($item.service)
                    ip_version   = $item.ip_version
                    country      = $item.country
                    status       = $item.status
                    reason       = $item.reason
                })
            }
        }
    }
    $State.Attention = @($collapsed | Sort-Object is_collapsed, severity, order)

    # Counts
    $nonCdnServices = @($State.Results | Where-Object { $_.group -ne 'cdn' } | ForEach-Object { "$($_.group)|$($_.service)" } | Select-Object -Unique)
    $State.ChecksTotal = $nonCdnServices.Count

    $abnormalServices = @(
        $State.Results | Where-Object {
            (Test-IsFailed $_) -or ($_.group -eq 'geoip' -and $_.country -and $State.Verdict -and $_.country -ne $State.Verdict)
        } | ForEach-Object { "$($_.group)|$($_.service)" } | Select-Object -Unique
    )
    $State.ChecksNormal = $State.ChecksTotal - $abnormalServices.Count
}

#endregion Analysis

#region Report Rendering (Text & JSON)

function Get-HealthLevel {
    if ($State.ChecksTotal -eq 0) { return $CHECKS_GOOD }
    $pct = [math]::Floor(($State.ChecksNormal * 100) / $State.ChecksTotal)
    if ($pct -ge $CHECKS_GOOD_PERCENT) { return $CHECKS_GOOD }
    if ($pct -ge $CHECKS_FAIR_PERCENT) { return $CHECKS_FAIR }
    return $CHECKS_POOR
}

function Format-Bar([string]$Color, [int]$Filled, [int]$Total, [int]$Width) {
    if ($Total -le 0) { return '' }
    $fw = [math]::Floor(($Width * $Filled) / $Total)
    return "$Color$(Repeat-Char $SUMMARY_BAR_CHAR $fw)$C_DIM$(Repeat-Char $SUMMARY_BAR_REST ($Width - $fw))$C_RESET"
}

function Print-BarBlock([string[]]$Lines) {
    foreach ($l in $Lines) {
        $trimmed = $l.TrimEnd()
        if (-not $trimmed) {
            Write-Host (Paint $C_BAR $HEADER_MARK)
        } else {
            Write-Host "$(Paint $C_BAR $HEADER_MARK)$(' ' * $CARD_CONTENT_INDENT)$trimmed"
        }
    }
    Write-Host ''
}

function Render-TitledCard([string]$TitleColor, [string]$Title, [int]$Width, [int]$MinHeight, [string[]]$ContentLines, [string]$Summary = '') {
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($cl in $ContentLines) { $lines.Add($cl) }
    while ($lines.Count -gt 0 -and -not $lines[$lines.Count - 1]) {
        $lines.RemoveAt($lines.Count - 1)
    }
    $h = [math]::Max($lines.Count, $MinHeight)

    $label = if ($Summary) {
        "$(Paint $TitleColor " $(Get-GroupLabel $Title)") $(Paint $C_DIM $MID_DOT) $Summary "
    } else {
        Paint $TitleColor " $(Get-GroupLabel $Title) "
    }
    $topRest = $Width - $CARD_SIDES_WIDTH - $CARD_TITLE_OFFSET - (Get-VisibleLength $label)
    $out = [System.Collections.Generic.List[string]]::new()
    $out.Add("$C_DIM$CARD_TOP_LEFT$(Repeat-Char $CARD_HORIZONTAL $CARD_TITLE_OFFSET)$label$C_DIM$(Repeat-Char $CARD_HORIZONTAL $topRest)$CARD_TOP_RIGHT$C_RESET")

    for ($i = 0; $i -lt $h; $i++) {
        $ln = if ($i -lt $lines.Count) { $lines[$i].TrimEnd() } else { '' }
        $fill = [math]::Max(0, $Width - $CARD_SIDES_WIDTH - $CARD_CONTENT_INDENT - $CARD_TRAILING_GAP - (Get-VisibleLength $ln))
        $out.Add("$C_DIM$CARD_SIDE$C_RESET$(' ' * $CARD_CONTENT_INDENT)$ln$(' ' * ($fill + $CARD_TRAILING_GAP))$C_DIM$CARD_SIDE$C_RESET")
    }
    $out.Add("$C_DIM$CARD_BOTTOM_LEFT$(Repeat-Char $CARD_HORIZONTAL ($Width - $CARD_SIDES_WIDTH))$CARD_BOTTOM_RIGHT$C_RESET")
    return ,$out.ToArray()
}

function Render-CardPair([string]$LeftTitle, [string]$RightTitle, [string[]]$LeftLines, [string[]]$RightLines, [int]$LeftW, [int]$RightW) {
    $h = [math]::Max($LeftLines.Count, $RightLines.Count)
    $lc = Render-TitledCard $C_TITLE $LeftTitle $LeftW $h $LeftLines
    $rc = Render-TitledCard $C_TITLE $RightTitle $RightW $h $RightLines
    $out = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $lc.Count; $i++) {
        $rPart = if ($i -lt $rc.Count) { $rc[$i] } else { '' }
        $out.Add("$($lc[$i])$(' ' * $CARD_GAP)$rPart")
    }
    return ,$out.ToArray()
}

function Get-ReportColumns([string]$Group) {
    if (Test-CheckedOnce $Group) { return @($PROXY_IP_VERSION) }
    if (Test-DualStack) { return @('4', '6') }
    return @((Get-FirstIpVersion))
}

function Get-ColumnTitle([string]$Col) {
    switch ($Col) {
        '4' { return 'IPv4' }
        '6' { return 'IPv6' }
        $PROXY_IP_VERSION { return 'Proxy' }
    }
}

function Get-GroupRows([string]$Group) {
    $rows = @($State.Results | Where-Object { $_.group -eq $Group })
    $services = @($rows | ForEach-Object { $_.service } | Select-Object -Unique)
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($svc in $services) {
        $svcRows = @($rows | Where-Object { $_.service -eq $svc })
        $r4 = ($svcRows | Where-Object { $_.ip_version -eq '4' } | Select-Object -First 1)
        if (-not $r4) { $r4 = $svcRows[0] }
        $r6 = ($svcRows | Where-Object { $_.ip_version -eq '6' } | Select-Object -First 1)
        if (-not $r6) { $r6 = $svcRows[0] }
        $cellFn = {
            param($r)
            if ($r.reason -eq $REASON_DAILY_LIMIT) { return $MAXMIND_LIMIT_CELL }
            if ($r.status -eq $STATUS_YES -and $r.country) { return $r.country }
            if (-not $r.status) { return $STATUS_UNKNOWN }
            return $r.status
        }
        $out.Add([pscustomobject]@{
            service = $svc
            v4      = (& $cellFn $r4)
            v6      = (& $cellFn $r6)
        })
    }
    return ,$out.ToArray()
}

function Build-CardRows([string]$Group, [int]$NameWidth, [int]$CellWidth, [object[]]$Rows) {
    $cols = Get-ReportColumns $Group
    $lines = [System.Collections.Generic.List[string]]::new()
    $hdr = ' ' + (Pad-Cell $C_DIM 'Service' $NameWidth)
    foreach ($col in $cols) { $hdr += (Pad-Cell $C_DIM (Get-ColumnTitle $col) $CellWidth) }
    $lines.Add($hdr)
    foreach ($r in $Rows) {
        $ln = ' ' + (Pad-Cell '' $r.service $NameWidth) + (Format-GridCell $r.v4 $CellWidth)
        if (Test-ProtocolColumns $Group) {
            $ln += (Format-GridCell $r.v6 $CellWidth)
        }
        $lines.Add($ln)
    }
    return ,$lines.ToArray()
}

function Wrap-Words([int]$Width, [string]$Text) {
    $parts = $Text -split '\s+' | Where-Object { $_ }
    $lines = [System.Collections.Generic.List[string]]::new()
    $cur = ''
    foreach ($p in $parts) {
        if ($cur -and ($cur.Length + 1 + $p.Length -gt $Width)) {
            $lines.Add($cur)
            $cur = ''
        }
        $cur = if ($cur) { "$cur $p" } else { $p }
    }
    $lines.Add($cur)
    return ,$lines.ToArray()
}

function Print-Report([string]$CurlExe, [hashtable]$HttpCache) {
    $isServiceReport = ($State.SelectedGroups.Count -eq 0)
    $hasGeoipResults = (@($State.Results | Where-Object { $_.group -eq 'geoip' }).Count -gt 0)
    $isGeoipListShown = ($State.GeoipBreakdown -or ($State.SelectedGroups -join ',') -eq 'geoip' -or $isServiceReport)
    $isGeoipSplit = ($hasGeoipResults -and (Test-ProtocolColumns 'geoip') -and $isGeoipListShown)

    if ((Test-ProtocolColumns 'platforms') -or $isGeoipSplit) {
        $leftW = $WIDE_LEFT_CARD_WIDTH
        $rightW = $WIDE_RIGHT_CARD_WIDTH
    } else {
        $leftW = $WIDE_LEFT_CARD_WIDTH - $LEFT_GRID_CELL
        $rightW = $WIDE_RIGHT_CARD_WIDTH - $RIGHT_GRID_CELL
    }
    $fullW = $leftW + $CARD_GAP + $rightW
    $rightColStart = $leftW + $CARD_GAP + 1
    $rightColWidth = $fullW - $CARD_SIDES_WIDTH - $CARD_CONTENT_INDENT - $CARD_TRAILING_GAP - $rightColStart
    $geoipLineWidth = $fullW - $CARD_SIDES_WIDTH - (2 * $CARD_CONTENT_INDENT) - (2 * $CARD_TRAILING_GAP)
    $checksBarWidth = $fullW - $CHECKS_BAR_MARGIN

    # Fetch CLDR country names if verdict exists
    $verdictCountryNames = @{}
    if ($State.Verdict -or $State.VerdictTied.Count -gt 0) {
        $rCldr = Invoke-CachedHttp -Cache $HttpCache -CurlExe $CurlExe -IpVersion (Get-FirstIpVersion) `
            -Url $CONFIG.CLDR_TERRITORIES_URL -Timeout $State.Timeout -ProxyAddr $State.ProxyAddr `
            -InterfaceName $State.InterfaceName -WorkDir $State.WorkDir
        $cldr = Parse-JsonSafe $rCldr.Body
        if ($cldr) {
            foreach ($vc in (@($State.Verdict) + $State.VerdictTied | Where-Object { $_ })) {
                try { $verdictCountryNames[$vc] = [string]$cldr.main.en.localeDisplayNames.territories.$vc } catch {}
            }
        }
    }

    # Header
    $ipVers = @(); $ipVals = @(); $nets = @()
    if ($State.ExternalIPv4) {
        $ipVers += '4'
        $ipVals += $State.ExternalIPv4
        $asn = $State.RegASN['4']; $org = $State.RegOrg['4']
        $nets += $(if ($asn) { "AS$asn$(if ($org) { " $org" } else { '' })" } else { "$org" })
    }
    if ($State.ExternalIPv6) {
        $ipVers += '6'
        $ipVals += $State.ExternalIPv6
        $asn = $State.RegASN['6']; $org = $State.RegOrg['6']
        $nets += $(if ($asn) { "AS$asn$(if ($org) { " $org" } else { '' })" } else { "$org" })
    }
    $exitLbl = if ($State.ProxyAddr) { 'proxy' } elseif ($State.InterfaceName) { "$($State.InterfaceName) interface" } else { '' }
    $vNameList = @($verdictCountryNames.Values | Where-Object { $_ })
    $valW = (($ipVals + @($exitLbl) + $vNameList | ForEach-Object { Get-VisibleLength $_ } | Measure-Object -Maximum).Maximum) + $NAME_GAP
    $netW = (($nets | ForEach-Object { Get-VisibleLength $_ } | Measure-Object -Maximum).Maximum) + $NAME_GAP

    $hdrLines = [System.Collections.Generic.List[string]]::new()
    $hdrLines.Add(" $(Paint $C_DIM "Made with $(Paint $C_NO '<3')$C_DIM by $AUTHOR $MID_DOT") $($SCRIPT_URL.Replace('https://', ''))")
    $hdrLines.Add('')
    for ($i = 0; $i -lt $ipVers.Count; $i++) {
        $v = $ipVers[$i]
        $rc = if ($State.RegCountry.ContainsKey($v) -and $State.RegCountry[$v]) { $State.RegCountry[$v] } else { $SYMBOL_UNKNOWN }
        $hdrLines.Add(" $(Pad-Cell '' "IPv$v" $HEADER_LABEL_WIDTH)$(Pad-Cell $C_VALUE $ipVals[$i] $valW)$(Pad-Cell '' $nets[$i] $netW)$(Paint $C_DIM $REGISTERED_NOTE) $(Paint $C_VALUE (Get-CountryLabel $rc))")
    }
    $mmVals = @($State.RegMaxMindFailure.Values | Where-Object { $_ })
    if ($mmVals -contains $REASON_DAILY_LIMIT) {
        $hdrLines.Add(" $(' ' * $HEADER_LABEL_WIDTH)$(Paint $C_DIM $MAXMIND_LIMIT_HEADER_NOTE)")
    } elseif ($mmVals.Count -gt 0) {
        $hdrLines.Add(" $(' ' * $HEADER_LABEL_WIDTH)$(Paint $C_DIM $MAXMIND_FAILURE_HEADER_NOTE)")
    }
    if ($exitLbl) {
        $exitsText = if (Test-DualStack) { $DUAL_STACK_EXITS } else { "IPv$(Get-FirstIpVersion) only" }
        $hdrLines.Add(" $(' ' * $HEADER_LABEL_WIDTH)$(Pad-Cell $C_VALUE $exitLbl $valW)$(Paint $C_DIM $EXITS_NOTE) $(Paint $C_VALUE $exitsText)")
    }

    if (-not $isServiceReport) {
        $hl = Get-HealthLevel
        $badgeColor = switch ($hl) { $CHECKS_GOOD { $C_BADGE } $CHECKS_FAIR { $C_BADGE_FAIR } default { $C_BADGE_POOR } }
        $barColor   = switch ($hl) { $CHECKS_GOOD { $C_BAR }   $CHECKS_FAIR { $C_BAR_FAIR }   default { $C_BAR_POOR } }

        $vCountries = if ($State.Verdict) { @($State.Verdict) } else { @($State.VerdictTied) }
        $vNote = if ($State.Verdict) { $VERDICT_NOTE } else { $TIE_NOTE }
        if (@($vCountries).Count -gt 0) {
            $hdrLines.Add('')
            foreach ($vc in $vCountries) {
                $cname = if ($verdictCountryNames.ContainsKey($vc) -and $verdictCountryNames[$vc]) { $verdictCountryNames[$vc] } else { $vc }
                $noteStr = if ($vNote) { Paint $C_DIM $vNote } else { '' }
                $hdrLines.Add(" $(Pad-Cell '' (Paint $badgeColor " $vc ") $HEADER_LABEL_WIDTH)$(Pad-Cell $C_VALUE $cname $valW)$noteStr")
                $vNote = ''
            }
        }
        if ($State.ChecksTotal -gt 0) {
            $hdrLines.Add(" $(Format-Bar $barColor $State.ChecksNormal $State.ChecksTotal $checksBarWidth)  $(Paint $C_DIM "$($State.ChecksNormal)/$($State.ChecksTotal) $CHECKS_PASSED_NOTE")")
        }
    }
    Print-BarBlock $hdrLines.ToArray()

    # Cards
    $allCards = [System.Collections.Generic.List[string]]::new()

    # Attention card
    if ($State.ShowAttention -and -not $isServiceReport -and $State.Attention.Count -gt 0) {
        $attRows = [System.Collections.Generic.List[string]]::new()
        $cols = @(Get-ReportColumns 'platforms')
        $tLine = ' ' + (Pad-Cell $C_DIM 'Service' $LEFT_GRID_NAME)
        foreach ($col in $cols) { $tLine += (Pad-Cell $C_DIM (Get-ColumnTitle $col) $LEFT_GRID_CELL) }
        $attRows.Add((Pad-Visible $tLine $rightColStart) + (Paint $C_DIM 'Issue'))

        foreach ($item in $State.Attention) {
            $svcsArr = @($item.services)
            $svcTitle = if ($svcsArr.Count -eq 1) { $svcsArr[0] } else { "$($svcsArr.Count) services" }
            $val = if ($item.country) { $item.country } elseif ($item.status) { $item.status } else { $STATUS_UNKNOWN }
            $rLine = ' ' + (Pad-Cell $C_VALUE $svcTitle $LEFT_GRID_NAME)
            foreach ($col in $cols) {
                if ($cols.Count -eq 1 -or $item.ip_version -eq $col -or $item.ip_version -eq $BOTH_IP_VERSION) {
                    $rLine += (Format-GridCell $val $LEFT_GRID_CELL)
                } else {
                    $rLine += (Paint $C_DIM (Pad-Visible $ATTENTION_EMPTY_CELL $LEFT_GRID_CELL))
                }
            }
            $rText = if ($svcsArr.Count -gt 1) { "$($item.reason):" } else { $item.reason }
            $wrapped = @(Wrap-Words $rightColWidth $rText)
            $attRows.Add((Pad-Visible $rLine $rightColStart) + $wrapped[0])
            for ($wi = 1; $wi -lt $wrapped.Count; $wi++) {
                $attRows.Add((' ' * $rightColStart) + $wrapped[$wi])
            }
            if ($svcsArr.Count -gt 1) {
                $svcListText = $svcsArr -join ', '
                $svcWrapped = @(Wrap-Words $rightColWidth $svcListText)
                $maxShow = [math]::Min($ATTENTION_LIST_LINES, $svcWrapped.Count)
                for ($si = 0; $si -lt $maxShow; $si++) {
                    $attRows.Add((' ' * $rightColStart) + (Paint $C_DIM $svcWrapped[$si]))
                }
            }
        }
        foreach ($cl in (Render-TitledCard $C_WARN 'Attention' $fullW 0 $attRows.ToArray())) { $allCards.Add($cl) }
    }

    # Helper for halves card
    $renderHalves = {
        param([string]$Group, [string]$Title)
        $gRows = Get-GroupRows $Group
        if ($gRows.Count -eq 0) { return @() }
        $half = [math]::Ceiling($gRows.Count / 2.0)
        $leftR = @($gRows[0..($half - 1)])
        $rightR = if ($gRows.Count -gt $half) { @($gRows[$half..($gRows.Count - 1)]) } else { @() }
        $lLines = Build-CardRows $Group $LEFT_GRID_NAME $LEFT_GRID_CELL $leftR
        $rLines = if ($rightR.Count -gt 0) { Build-CardRows $Group $RIGHT_GRID_NAME $RIGHT_GRID_CELL $rightR } else { @() }
        $combined = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $lLines.Count; $i++) {
            if ($i -lt $rLines.Count) {
                $combined.Add((Pad-Visible $lLines[$i] $rightColStart) + $rLines[$i].TrimStart(' '))
            } else {
                $combined.Add($lLines[$i])
            }
        }
        return (Render-TitledCard $C_TITLE $Title $fullW 0 $combined.ToArray())
    }

    # Platforms & AI
    $pRows = Get-GroupRows 'platforms'
    $aRows = Get-GroupRows 'ai'
    if ($pRows.Count -gt 0 -and $aRows.Count -gt 0) {
        $pLines = Build-CardRows 'platforms' $LEFT_GRID_NAME $LEFT_GRID_CELL $pRows
        $aLines = Build-CardRows 'ai' $RIGHT_GRID_NAME $RIGHT_GRID_CELL $aRows
        foreach ($cl in (Render-CardPair 'Platforms' 'AI' $pLines $aLines $leftW $rightW)) { $allCards.Add($cl) }
    } else {
        if ($pRows.Count -gt 0) { foreach ($cl in (& $renderHalves 'platforms' 'Platforms')) { $allCards.Add($cl) } }
        if ($aRows.Count -gt 0) { foreach ($cl in (& $renderHalves 'ai' 'AI')) { $allCards.Add($cl) } }
    }

    # Availability
    $avRows = Get-GroupRows 'availability'
    if ($avRows.Count -gt 0) {
        foreach ($cl in (& $renderHalves 'availability' 'Availability')) { $allCards.Add($cl) }
    }

    # GeoIP
    $geoRows = @($State.Results | Where-Object { $_.group -eq 'geoip' })
    if ($geoRows.Count -gt 0) {
        if ($isServiceReport) {
            foreach ($cl in (& $renderHalves 'geoip' 'GeoIP')) { $allCards.Add($cl) }
        } else {
            $ref = $State.Verdict
            if (-not $ref) {
                $maj = @($geoRows | Where-Object { $_.status -eq $STATUS_YES -and $_.country } | Group-Object country | Sort-Object Count -Descending | Select-Object -First 1)
                if ($maj.Count -gt 0) { $ref = $maj[0].Name }
            }
            $byGeoSvc = $geoRows | Group-Object service
            $counted = @($byGeoSvc | Where-Object { @($_.Group | Where-Object { $_.reason -ne $REASON_DAILY_LIMIT }).Count -gt 0 })
            $limited = ($byGeoSvc.Count -gt $counted.Count)
            $agreeCount = 0
            foreach ($gs in $counted) {
                $cList = @($gs.Group | Where-Object { $_.status -eq $STATUS_YES -and $_.country } | ForEach-Object { $_.country })
                if ($cList.Count -gt 0 -and (@($cList | Where-Object { $_ -ne $ref }).Count -eq 0)) {
                    $agreeCount++
                }
            }
            if ($counted.Count -gt 0 -or $limited) {
                $refDisp = if ($ref) { $ref } else { $SYMBOL_UNKNOWN }
                $summary = "$(Paint $C_VALUE (Get-CountryLabel $refDisp)) $(Paint $C_DIM "$agreeCount/$($counted.Count)")"
                $gContent = [System.Collections.Generic.List[string]]::new()
                $gContent.Add(" $(Format-Bar $C_BAR $agreeCount $counted.Count $geoipLineWidth)")
                if ($isGeoipListShown) {
                    $gRows = Get-GroupRows 'geoip'
                    $half = [math]::Ceiling($gRows.Count / 2.0)
                    $leftR = @($gRows[0..($half - 1)])
                    $rightR = if ($gRows.Count -gt $half) { @($gRows[$half..($gRows.Count - 1)]) } else { @() }
                    $lLines = Build-CardRows 'geoip' $LEFT_GRID_NAME $LEFT_GRID_CELL $leftR
                    $rLines = if ($rightR.Count -gt 0) { Build-CardRows 'geoip' $RIGHT_GRID_NAME $RIGHT_GRID_CELL $rightR } else { @() }
                    for ($i = 0; $i -lt $lLines.Count; $i++) {
                        if ($i -lt $rLines.Count) {
                            $gContent.Add((Pad-Visible $lLines[$i] $rightColStart) + $rLines[$i].TrimStart(' '))
                        } else {
                            $gContent.Add($lLines[$i])
                        }
                    }
                } else {
                    $devs = @($geoRows | Where-Object { $_.status -eq $STATUS_YES -and $_.country -and $_.country -ne $ref } | Group-Object { "$($_.country)|$($_.ip_version)" })
                    $cw = $GEOIP_COUNTRY_WIDTH + $State.CountryExtra
                    foreach ($d in $devs) {
                        $cCode = $d.Group[0].country
                        $iv = $d.Group[0].ip_version
                        $proto = if (Test-ProtocolColumns 'geoip') { "v$iv" } else { '' }
                        $svcs = @($d.Group | ForEach-Object { $_.service }) -join ', '
                        $wLines = Wrap-Words ($geoipLineWidth - $cw - $proto.Length - 1) $svcs
                        $firstLn = (Format-CountryCell $cCode $cw) + (Pad-Visible $wLines[0] ($geoipLineWidth - $cw - $proto.Length))
                        $gContent.Add(" $firstLn$(Paint $C_DIM $proto)")
                        for ($wi = 1; $wi -lt $wLines.Count; $wi++) {
                            $gContent.Add(" $(' ' * $cw)$($wLines[$wi])")
                        }
                    }
                    if ($agreeCount -eq $counted.Count) {
                        $em = if ($State.ShowEmoji) { "$GEOIP_AGREEMENT_EMOJI " } else { '' }
                        $gContent.Add(" $em$(Paint $C_YES $GEOIP_AGREEMENT_NOTE)")
                    }
                    if ($limited) {
                        $gContent.Add(" $(Paint $C_DIM $MAXMIND_LIMIT_SUMMARY_NOTE)")
                    }
                }
                foreach ($cl in (Render-TitledCard $C_TITLE 'GeoIP' $fullW 0 $gContent.ToArray() $summary)) { $allCards.Add($cl) }
            }
        }
    }

    if ($allCards.Count -gt 0) {
        foreach ($cl in $allCards) { Write-Host $cl }
        Write-Host ''
    }

    # CDN block
    $cdnRows = @($State.Results | Where-Object { $_.group -eq 'cdn' })
    if ($cdnRows.Count -gt 0) {
        $cLines = [System.Collections.Generic.List[string]]::new()
        $cLines.Add(" $(Paint $C_TITLE (Get-GroupLabel 'CDN'))")
        $cols = Get-ReportColumns 'cdn'
        $hdr = ' ' + (Pad-Cell $C_DIM 'Service' $LEFT_GRID_NAME)
        foreach ($col in $cols) { $hdr += (Pad-Cell $C_DIM (Get-ColumnTitle $col) $LEFT_GRID_CELL) }
        $cLines.Add((Pad-Visible $hdr $rightColStart) + (Paint $C_DIM 'Node'))

        $cdnSvcs = @($cdnRows | ForEach-Object { $_.service } | Select-Object -Unique)
        foreach ($svc in $cdnSvcs) {
            $sRows = @($cdnRows | Where-Object { $_.service -eq $svc })
            $r4 = ($sRows | Where-Object { $_.ip_version -eq '4' } | Select-Object -First 1)
            if (-not $r4) { $r4 = $sRows[0] }
            $r6 = ($sRows | Where-Object { $_.ip_version -eq '6' } | Select-Object -First 1)
            if (-not $r6) { $r6 = $sRows[0] }

            $cdnCell = { param($r) if ($r.status -ne $STATUS_YES) { Format-StatusCell $r.status $LEFT_GRID_CELL } else { Paint $C_VALUE (Pad-Visible (Get-CountryLabel $r.country) $LEFT_GRID_CELL) } }
            $cdnNode = { param($r) if ($r.status -ne $STATUS_YES) { Paint $C_DIM $SYMBOL_UNKNOWN } else { $n = if ($r.node) { $r.node } else { $r.iata }; Paint $C_VALUE $n } }

            $cells = (& $cdnCell $r4)
            $nodes = (& $cdnNode $r4)
            if (Test-ProtocolColumns 'cdn') {
                $cells += (& $cdnCell $r6)
                $nodes += " $(Paint $C_DIM $MID_DOT) $(& $cdnNode $r6)"
            }
            $cLines.Add((Pad-Visible (" $(Pad-Cell '' $svc $LEFT_GRID_NAME)$cells") $rightColStart) + $nodes)
        }
        Print-BarBlock $cLines.ToArray()
    }

    # Legend
    if (@($State.Results | Where-Object { $_.group -ne 'cdn' }).Count -gt 0) {
        $sep = " $(Paint $C_DIM $MID_DOT) "
        $leg = "$(Paint $C_YES $SYMBOL_YES) $(Paint $C_DIM 'available')$sep" +
               "$(Paint $C_NO $SYMBOL_NO) $(Paint $C_DIM 'region blocked')$sep" +
               "$(Paint $C_NO $SYMBOL_IPBLOCK) $(Paint $C_DIM 'IP blocked')$sep" +
               "$(Paint $C_DIM "$SYMBOL_UNKNOWN unknown")"
        if (Test-ProtocolColumns 'platforms') {
            $leg += "$sep$(Paint $C_DIM "$SYMBOL_NONE no IPv6")"
        }
        Write-Host "$(' ' * $LEGEND_INDENT)$leg"
        if (Test-CheckedOnce 'platforms') {
            Write-Host "$(' ' * $LEGEND_INDENT)$(Paint $C_DIM $PROXY_CHECKED_ONCE_NOTE)"
        }
        Write-Host ''
    }
}

function Print-JsonReport {
    $nullIfEmpty = { param([string]$s) if ($s) { $s } else { $null } }

    $addrObj = {
        param([string]$Ver)
        $ip = if ($Ver -eq '4') { $State.ExternalIPv4 } else { $State.ExternalIPv6 }
        if (-not $ip) { return $null }
        $asnVal = if ($State.RegASN.ContainsKey($Ver) -and $State.RegASN[$Ver]) { [int]$State.RegASN[$Ver] } else { $null }
        return [ordered]@{
            ip              = $ip
            asn             = $asnVal
            org             = (& $nullIfEmpty $State.RegOrg[$Ver])
            registered      = (& $nullIfEmpty $State.RegCountry[$Ver])
            maxmind_failure = (& $nullIfEmpty $State.RegMaxMindFailure[$Ver])
        }
    }

    $protoRes = {
        param($r)
        if (-not $r) { return $null }
        $acc = if (($r.group -eq 'availability' -or $r.group -eq 'ai') -and $r.status -ne $STATUS_NONE) { & $nullIfEmpty $r.status } else { $null }
        $o = [ordered]@{
            country = (& $nullIfEmpty $r.country)
            access  = $acc
            reason  = (& $nullIfEmpty $r.reason)
        }
        if ($r.PSObject.Properties['iata']) {
            $o['iata'] = (& $nullIfEmpty $r.iata)
            $o['node'] = (& $nullIfEmpty $r.node)
        }
        return $o
    }

    $resultsMap = [ordered]@{}
    foreach ($grp in $SERVICE_GROUPS) {
        $gRows = @($State.Results | Where-Object { $_.group -eq $grp })
        $ids = @($gRows | ForEach-Object { $_.id } | Select-Object -Unique)
        $entries = [System.Collections.Generic.List[object]]::new()
        foreach ($id in $ids) {
            $sRows = @($gRows | Where-Object { $_.id -eq $id })
            $r4 = ($sRows | Where-Object { $_.ip_version -eq '4' } | Select-Object -First 1)
            $r6 = ($sRows | Where-Object { $_.ip_version -eq '6' } | Select-Object -First 1)
            $rp = ($sRows | Where-Object { $_.ip_version -eq $PROXY_IP_VERSION } | Select-Object -First 1)
            $entries.Add([ordered]@{
                id      = $id
                service = $sRows[0].service
                ipv4    = (& $protoRes $r4)
                ipv6    = (& $protoRes $r6)
                proxy   = (& $protoRes $rp)
            })
        }
        $resultsMap[$grp] = $entries.ToArray()
    }

    $attList = [System.Collections.Generic.List[object]]::new()
    foreach ($a in $State.Attention) {
        $acc = if ($a.status -eq $STATUS_YES -or $a.status -eq $STATUS_NONE) { $null } else { & $nullIfEmpty $a.status }
        $attList.Add([ordered]@{
            services   = $a.services
            ip_version = $a.ip_version
            country    = (& $nullIfEmpty $a.country)
            access     = $acc
            reason     = (& $nullIfEmpty $a.reason)
        })
    }

    $report = [ordered]@{
        '$schema' = $JSON_SCHEMA_URL
        version   = $JSON_VERSION
        ipv4      = (& $addrObj '4')
        ipv6      = (& $addrObj '6')
        verdict   = [ordered]@{
            country = (& $nullIfEmpty $State.Verdict)
            tied    = $State.VerdictTied
        }
        attention = $attList.ToArray()
        results   = $resultsMap
    }

    Write-Output ($report | ConvertTo-Json -Depth 10)
}

#endregion Report Rendering

#region Main

function Main([string[]]$CliArgs) {
    Parse-CliArgs $CliArgs
    Test-CliArgs
    Resolve-Selection

    $curlCmd = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if (-not $curlCmd) {
        Write-ErrExit 'curl.exe is required (built into Windows 10 1803+ / Server 2019+)'
    }
    $curlExe = $curlCmd.Source

    $State.WorkDir = Join-Path $env:TEMP ("ipregion-" + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $State.WorkDir -Force
    $httpCache = [hashtable]::Synchronized(@{})

    try {
        $showProgress = (-not [Console]::IsErrorRedirected -and -not $State.Verbose -and -not $State.JsonOutput)
        if ($showProgress) {
            [Console]::Error.Write("$(Paint $C_BAR $SPINNER_FRAMES[0]) Detecting IP addresses...")
        }
        Invoke-IpDiscovery $curlExe
        Invoke-RegistrationLookup $curlExe $httpCache
        if ($showProgress) {
            [Console]::Error.Write("`r$(' ' * 40)`r")
        }

        # Build job list
        $jobsToRun = [System.Collections.Generic.List[object]]::new()
        foreach ($chk in $ALL_CHECKS) {
            $grp = ($chk -split '/')[0]
            if (($grp -in $State.SelectedGroups) -or ($chk -in $State.SelectedChecks)) {
                if (Test-CheckedOnce $grp) {
                    $jobsToRun.Add(@{ CheckId = $chk; IpVersion = $PROXY_IP_VERSION })
                } else {
                    if ($State.ExternalIPv4) { $jobsToRun.Add(@{ CheckId = $chk; IpVersion = '4' }) }
                    if ($State.ExternalIPv6) { $jobsToRun.Add(@{ CheckId = $chk; IpVersion = '6' }) }
                }
            }
        }

        $ctx = @{
            Config              = $CONFIG
            Cache               = $httpCache
            CurlExe             = $curlExe
            Timeout             = $State.Timeout
            ProxyAddr           = $State.ProxyAddr
            InterfaceName       = $State.InterfaceName
            WorkDir             = $State.WorkDir
            ExternalIPv4        = $State.ExternalIPv4
            ExternalIPv6        = $State.ExternalIPv6
            YouTubeLang         = $State.YouTubeLang
            MaxMindToken        = $State.MaxMindToken
            MaxMindTokenFailure = $State.MaxMindTokenFailure
            HttpHelperCode      = $HttpHelperScript.ToString()
        }

        $pool = [runspacefactory]::CreateRunspacePool(1, $MAX_PARALLEL_JOBS)
        $pool.Open()
        $handles = [System.Collections.Generic.List[object]]::new()
        $results = [System.Collections.Generic.List[object]]::new()

        try {
            foreach ($j in $jobsToRun) {
                $ps = [powershell]::Create()
                $ps.RunspacePool = $pool
                $null = $ps.AddScript($CheckWorkerScript).AddArgument($j.CheckId).AddArgument($j.IpVersion).AddArgument($ctx)
                $handles.Add([pscustomobject]@{ Ps = $ps; Handle = $ps.BeginInvoke(); Done = $false; CheckId = $j.CheckId; IpVersion = $j.IpVersion })
            }

            $frame = 0
            $totalJobs = $handles.Count
            $finishedJobs = 0

            while ($finishedJobs -lt $totalJobs) {
                foreach ($h in $handles) {
                    if (-not $h.Done -and $h.Handle.IsCompleted) {
                        $h.Done = $true
                        $finishedJobs++
                        try {
                            $res = $h.Ps.EndInvoke($h.Handle)
                            if ($res) {
                                foreach ($r in $res) {
                                    $results.Add($r)
                                    Write-LogVerbose "$($r.group) / $($r.service) IPv$($r.ip_version): country $($r.country), status $($r.status), reason $($r.reason)"
                                }
                            }
                        } catch {
                            Write-LogVerbose "Worker error for $($h.CheckId): $_"
                        }
                    }
                }
                if ($showProgress) {
                    $sp = $SPINNER_FRAMES[$frame % $SPINNER_FRAMES.Count]
                    $frame++
                    $barW = 24
                    $doneW = if ($totalJobs -gt 0) { [math]::Floor(($barW * $finishedJobs) / $totalJobs) } else { 0 }
                    $bar = "$C_BAR$(Repeat-Char $SUMMARY_BAR_CHAR $doneW)$C_DIM$(Repeat-Char $SUMMARY_BAR_REST ($barW - $doneW))$C_RESET"
                    [Console]::Error.Write("`r$(Paint $C_BAR $sp) Checking services  $bar  $finishedJobs/$totalJobs")
                }
                if ($finishedJobs -lt $totalJobs) { Start-Sleep -Milliseconds 100 }
            }
            if ($showProgress) {
                [Console]::Error.Write("`r$(' ' * 65)`r")
            }
        } finally {
            foreach ($h in $handles) { $h.Ps.Dispose() }
            $pool.Close()
            $pool.Dispose()
        }

        $State.Results = $results.ToArray()
        Compute-Verdict
        Compute-AttentionAndCounts

        if ($State.JsonOutput) {
            Print-JsonReport
        } else {
            Print-Report $curlExe $httpCache
        }

        if ($State.Debug) {
            $dbgFile = Join-Path (Get-Location) ("ipregion-debug-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".log")
            [System.IO.File]::WriteAllLines($dbgFile, $State.DebugLines.ToArray(), [System.Text.UTF8Encoding]::new($false))
            [Console]::Error.WriteLine("Debug log saved to: $dbgFile")
        }
    } finally {
        if ($State.WorkDir -and (Test-Path $State.WorkDir)) {
            Remove-Item -LiteralPath $State.WorkDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Main $args
