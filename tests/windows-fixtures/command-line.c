typedef unsigned short WideChar;

__declspec(dllimport) const WideChar *GetCommandLineW(void);

int winbridge_main(void)
{
    static const WideChar flag[] = {' ', '-', '-', 'i', 'n', '-', 'p', 'r', 'o', 'c', 'e',
                                   's', 's', '-', 'g', 'p', 'u', 0};
    for (const WideChar *line = GetCommandLineW(); *line; ++line) {
        unsigned int index = 0;
        while (flag[index] && line[index] == flag[index]) ++index;
        if (!flag[index] && (!line[index] || line[index] == ' ')) return 20;
    }
    return 0;
}
