// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.
//
// WebPWriter <width> <height> <quality 0-100>
//
// Reads pixels from standard input, four bytes each (red, green, blue, transparency),
// and writes a WebP file to standard output.

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "src/webp/encode.h"

static int fail(const char* message) {
    fprintf(stderr, "%s\n", message);
    return 1;
}

int main(int argc, char** argv) {
    if (argc != 4) return fail("Usage: WebPWriter <width> <height> <quality>");
    const long width = strtol(argv[1], NULL, 10);
    const long height = strtol(argv[2], NULL, 10);
    const long quality = strtol(argv[3], NULL, 10);
    if (width < 1 || width > WEBP_MAX_DIMENSION || height < 1 || height > WEBP_MAX_DIMENSION) return fail("The picture is too large.");
    if (quality < 0 || quality > 100) return fail("The quality must be between 0 and 100.");

    const size_t size = (size_t)width * (size_t)height * 4;
    uint8_t* pixels = malloc(size);
    if (pixels == NULL) return fail("There is not enough memory for this picture.");
    if (fread(pixels, 1, size, stdin) != size) return fail("The picture is incomplete.");

    uint8_t* output = NULL;
    const size_t length = WebPEncodeRGBA(pixels, (int)width, (int)height, (int)width * 4, (float)quality, &output);
    free(pixels);
    if (length == 0) return fail("The picture could not be written.");
    const int complete = fwrite(output, 1, length, stdout) == length && fflush(stdout) == 0;
    WebPFree(output);
    return complete ? 0 : fail("The picture could not be written.");
}
