// Prints a Finder alias to a file. Finder finds the window background through one.
#include <CoreServices/CoreServices.h>
#include <stdio.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
int main(int argc, char **argv) {
    FSRef volume, file;
    AliasHandle alias = NULL;
    if (argc != 3 || FSPathMakeRef((const UInt8 *)argv[1], &volume, NULL) || FSPathMakeRef((const UInt8 *)argv[2], &file, NULL)
        || FSNewAlias(&volume, &file, &alias) || !alias) return 1;
    return fwrite(*alias, 1, GetAliasSize(alias), stdout) == 0;
}
