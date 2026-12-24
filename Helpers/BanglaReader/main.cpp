// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

// Reads lines of Bangla text with Tesseract. MacCare runs it as a separate program, so its memory is
// free again after every use and a crash cannot take the app down.
//
//   usage:   BanglaReader <folder with ben.traineddata>
//   stdin:   any number of grey pictures (binary PGM, 8 bit), one line of text each
//   stdout:  one row per word: picture index, left, right, confidence (0-100), text; separated by tabs
#include <tesseract/baseapi.h>
#include <tesseract/resultiterator.h>

#include <algorithm>
#include <atomic>
#include <cstdio>
#include <memory>
#include <string>
#include <thread>
#include <vector>

namespace {

struct Picture {
    int width = 0, height = 0;
    std::vector<unsigned char> pixels;
};

constexpr int maxSide = 20000;

bool readPicture(Picture &picture) {
    int maximum = 0;
    if (std::scanf(" P5 %d %d %d", &picture.width, &picture.height, &maximum) != 3) return false;
    if (picture.width < 1 || picture.height < 1 || picture.width > maxSide || picture.height > maxSide || maximum != 255) return false;
    std::getchar(); // The single separator before the pixels.
    picture.pixels.resize(static_cast<size_t>(picture.width) * picture.height);
    return std::fread(picture.pixels.data(), 1, picture.pixels.size(), stdin) == picture.pixels.size();
}

std::string readWords(tesseract::TessBaseAPI &api, const Picture &picture, size_t index) {
    api.SetImage(picture.pixels.data(), picture.width, picture.height, 1, picture.width);
    api.SetSourceResolution(300);
    std::string rows;
    if (api.Recognize(nullptr) != 0) return rows;
    std::unique_ptr<tesseract::ResultIterator> word(api.GetIterator());
    if (!word) return rows;
    do {
        std::unique_ptr<char[]> text(word->GetUTF8Text(tesseract::RIL_WORD));
        int left, top, right, bottom;
        if (!text || !word->BoundingBox(tesseract::RIL_WORD, &left, &top, &right, &bottom)) continue;
        rows += std::to_string(index) + '\t' + std::to_string(left) + '\t' + std::to_string(right) + '\t'
            + std::to_string(static_cast<int>(word->Confidence(tesseract::RIL_WORD))) + '\t' + text.get() + '\n';
    } while (word->Next(tesseract::RIL_WORD));
    return rows;
}

} // namespace

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    std::vector<Picture> pictures;
    for (Picture picture; readPicture(picture);) pictures.push_back(std::move(picture));

    std::vector<std::string> results(pictures.size());
    std::atomic<size_t> next{0};
    std::atomic<bool> failed{false};
    auto work = [&] {
        tesseract::TessBaseAPI api;
        if (api.Init(argv[1], "ben", tesseract::OEM_LSTM_ONLY) != 0) {
            failed = true;
            return;
        }
        api.SetPageSegMode(tesseract::PSM_SINGLE_LINE);
        for (size_t index; (index = next++) < pictures.size();) results[index] = readWords(api, pictures[index], index);
    };

    // Every thread loads the model again, so a few lines are faster with a single one.
    std::vector<std::thread> threads(std::min<size_t>(3, pictures.size() / 4));
    for (auto &thread : threads) thread = std::thread(work);
    work();
    for (auto &thread : threads) thread.join();

    if (failed) return 1;
    for (const auto &rows : results) std::fputs(rows.c_str(), stdout);
    return 0;
}
