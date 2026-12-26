#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    char extensionName[256];
    uint32_t specVersion;
} VkExtensionProperties;

typedef int32_t (WINAPI *EnumerateExtensions)(const char *, uint32_t *, VkExtensionProperties *);

int main(void)
{
    HMODULE library = LoadLibraryW(L"vulkan-1.dll");
    if (!library) {
        fprintf(stderr, "LoadLibrary failed: %lu\n", GetLastError());
        return 1;
    }

    EnumerateExtensions enumerate = (EnumerateExtensions)
        GetProcAddress(library, "vkEnumerateInstanceExtensionProperties");
    if (!enumerate) {
        fprintf(stderr, "vkEnumerateInstanceExtensionProperties is unavailable\n");
        FreeLibrary(library);
        return 1;
    }

    uint32_t count = 0;
    int32_t result = enumerate(NULL, &count, NULL);
    if (result != 0) {
        fprintf(stderr, "Extension enumeration failed: %ld\n", (long)result);
        FreeLibrary(library);
        return 1;
    }

    VkExtensionProperties *extensions = HeapAlloc(GetProcessHeap(), 0, count * sizeof(*extensions));
    if (!extensions) {
        FreeLibrary(library);
        return 1;
    }
    result = enumerate(NULL, &count, extensions);
    if (result != 0) {
        fprintf(stderr, "Extension enumeration failed: %ld\n", (long)result);
        HeapFree(GetProcessHeap(), 0, extensions);
        FreeLibrary(library);
        return 1;
    }

    BOOL surface = FALSE;
    BOOL win32Surface = FALSE;
    for (uint32_t i = 0; i < count; i++) {
        if (!strcmp(extensions[i].extensionName, "VK_KHR_surface")) surface = TRUE;
        if (!strcmp(extensions[i].extensionName, "VK_KHR_win32_surface")) win32Surface = TRUE;
    }

    printf("extensions=%lu surface=%d win32-surface=%d\n", (unsigned long)count, surface, win32Surface);
    HeapFree(GetProcessHeap(), 0, extensions);
    FreeLibrary(library);
    return !(surface && win32Surface);
}
