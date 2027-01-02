// Turns a .mat file into the binary form Filament loads.
//
// Filament ships a program for this (matc), but that one needs a newer Linux
// than GitHub's build machines have. This uses the same library underneath.
//
//   material_compiler <android|desktop> <in.mat> <out.filamat>

#include <backend/DriverEnums.h>
#include <filamat/MaterialBuilder.h>
#include <filamat/Package.h>
#include <filament/Engine.h>
#include <filament-matp/Config.h>
#include <filament-matp/MaterialParser.h>

#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <memory>
#include <string>

namespace {

class Settings final : public matp::Config {
public:
    explicit Settings(bool android) {
        mPlatform = android ? Platform::MOBILE : Platform::DESKTOP;
        mTargetApi = android ? TargetApi::OPENGL | TargetApi::VULKAN : TargetApi::VULKAN;
        mIncludeEssl1 = false; // OpenGL ES 3 and later only
        mInsertLineDirectives = false;
        mInsertLineDirectiveChecks = false;
    }
    Output* getOutput() const noexcept override { return nullptr; }
    Input* getInput() const noexcept override { return nullptr; }
    std::string toString() const noexcept override { return "lokara"; }
    std::string toPIISafeString() const noexcept override { return "lokara"; }
};

} // namespace

int main(int argc, char** argv) {
    if (argc != 4) {
        std::fprintf(stderr, "usage: material_compiler <android|desktop> <in> <out>\n");
        return 2;
    }
    std::ifstream in(argv[2], std::ios::binary);
    std::string const text{ std::istreambuf_iterator<char>(in), {} };
    if (!in || text.empty()) {
        std::fprintf(stderr, "%s: cannot be read\n", argv[2]);
        return 1;
    }
    ssize_t size = ssize_t(text.size());
    std::unique_ptr<char[]> copy(new char[text.size() + 1]);
    std::memcpy(copy.get(), text.c_str(), text.size() + 1);
    std::unique_ptr<const char[]> buffer(copy.release());

    filamat::MaterialBuilder::init();
    // The compiler needs worker threads; an engine without graphics lends its own.
    auto* engine = filament::Engine::create(filament::Engine::Backend::NOOP);
    if (!engine) {
        std::fprintf(stderr, "no worker threads\n");
        return 1;
    }

    Settings const settings(std::strcmp(argv[1], "android") == 0);
    filamat::MaterialBuilder builder;
    builder.platform(settings.getPlatform())
            .targetApi(settings.getTargetApi())
            .optimization(settings.getOptimizationLevel())
            .includeEssl1(settings.includeEssl1());
    matp::MaterialParser parser;
    auto const status = parser.parse(builder, settings, size, buffer);
    int result = 1;
    if (!status.isOk()) {
        std::fprintf(stderr, "%s: %s\n", argv[2], std::string(status.getMessage()).c_str());
    } else {
        filamat::Package const package = builder.build(engine->getJobSystem());
        if (package.isValid()) {
            std::ofstream out(argv[3], std::ios::binary);
            out.write(reinterpret_cast<char const*>(package.getData()),
                    std::streamsize(package.getSize()));
            result = out.good() ? 0 : 1;
        } else {
            std::fprintf(stderr, "%s: does not compile\n", argv[2]);
        }
    }
    filamat::MaterialBuilder::shutdown();
    filament::Engine::destroy(&engine);
    return result;
}
