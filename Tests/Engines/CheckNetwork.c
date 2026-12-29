#include <windows.h>
#include <winhttp.h>
#include <process.h>
#include <stdio.h>
#include <string.h>

#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #expr); exit(1); } } while (0)

static const WCHAR value[] = L"DefaultConnectionSettings";

static void prepare(void)
{
    intptr_t status = _spawnl(_P_WAIT, "Window.exe", "Window.exe", "prepare-network", "penglab.exe", NULL);
    if (status) {
        fprintf(stderr, "FAIL prepare-network returned %lld\n", (long long)status);
        exit(1);
    }
}

static void expect_auto(BOOL enabled)
{
    WINHTTP_CURRENT_USER_IE_PROXY_CONFIG config;
    CHECK(WinHttpGetIEProxyConfigForCurrentUser(&config));
    CHECK(config.fAutoDetect == enabled);
    CHECK(!config.lpszProxy && !config.lpszAutoConfigUrl && !config.lpszProxyBypass);
}

int main(int argc, char **argv)
{
    HKEY settings, connections;
    CHECK(GetFileAttributesW(L"C:\\p11-network-test") != INVALID_FILE_ATTRIBUTES);
    if (argc == 2 && !strcmp(argv[1], "--after-launcher")) {
        expect_auto(FALSE);
        puts("PASS WinHTTP auto-detection disabled by the launcher");
        return 0;
    }
    CHECK(!RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings",
                         0, KEY_READ | KEY_WRITE, &settings));
    CHECK(!RegCreateKeyExW(settings, L"Connections", 0, NULL, 0, KEY_READ | KEY_WRITE, NULL, &connections, NULL));
    CHECK(RegQueryValueExW(connections, value, NULL, NULL, NULL, NULL) == ERROR_FILE_NOT_FOUND);
    expect_auto(TRUE);
    prepare();
    expect_auto(FALSE);
    puts("PASS Wine default auto-detection disabled");

    const DWORD custom[16] = {0x46, 7, 9}; // User explicitly enabled auto-detection.
    CHECK(!RegSetValueExW(connections, value, 0, REG_BINARY, (const BYTE *)custom, sizeof(custom)));
    prepare();
    expect_auto(TRUE);
    DWORD actual[16], size = sizeof(actual);
    CHECK(!RegGetValueW(connections, NULL, value, RRF_RT_REG_BINARY, NULL, actual, &size));
    CHECK(size == sizeof(custom) && !memcmp(custom, actual, sizeof(custom)));
    CHECK(!RegDeleteValueW(connections, value));
    puts("PASS existing connection settings unchanged");

    const DWORD on = 1;
    const WCHAR proxy[] = L"proxy.invalid:8080", pac[] = L"http://proxy.invalid/pac";
    const struct { const WCHAR *name; DWORD type; const void *data; DWORD size; } cases[] = {
        {L"ProxyEnable", REG_DWORD, &on, sizeof(on)},
        {L"ProxyServer", REG_SZ, proxy, sizeof(proxy)},
        {L"ProxyOverride", REG_SZ, proxy, sizeof(proxy)},
        {L"AutoDetect", REG_DWORD, &on, sizeof(on)},
        {L"AutoConfigURL", REG_SZ, pac, sizeof(pac)}
    };
    for (unsigned i = 0; i < ARRAYSIZE(cases); i++) {
        CHECK(!RegSetValueExW(settings, cases[i].name, 0, cases[i].type, cases[i].data, cases[i].size));
        prepare();
        CHECK(RegQueryValueExW(connections, value, NULL, NULL, NULL, NULL) == ERROR_FILE_NOT_FOUND);
        DWORD type;
        size = sizeof(actual);
        CHECK(!RegQueryValueExW(settings, cases[i].name, NULL, &type, (BYTE *)actual, &size));
        CHECK(type == cases[i].type && size == cases[i].size && !memcmp(actual, cases[i].data, size));
        CHECK(!RegDeleteValueW(settings, cases[i].name));
    }
    RegCloseKey(connections);
    RegCloseKey(settings);
    puts("PASS explicit proxy and auto-configuration settings preserved");
    return 0;
}
