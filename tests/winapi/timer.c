#include <windows.h>

void timer_probe_entry(void)
{
    static const char result[] = "WINBRIDGE_TIMER_OK\n";
    LARGE_INTEGER frequency, first, second;
    DWORD written;

    if (!QueryPerformanceFrequency(&frequency) || frequency.QuadPart <= 0 ||
        !QueryPerformanceCounter(&first) || !QueryPerformanceCounter(&second) ||
        second.QuadPart < first.QuadPart)
        ExitProcess(2);

    if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), result, (DWORD)(sizeof(result) - 1), &written, NULL) ||
        written != sizeof(result) - 1)
        ExitProcess(3);

    ExitProcess(23);
}
