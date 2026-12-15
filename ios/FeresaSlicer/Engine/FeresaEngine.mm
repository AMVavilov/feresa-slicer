// SPDX-License-Identifier: AGPL-3.0-only
#import "FeresaEngine.h"
#include <OrcaCore/OrcaMobile.hpp>
#include <OrcaCore/Session.hpp>
#include <algorithm>
#include <cmath>
#include <fstream>
#include <stdexcept>

// src/libslic3r/Utils.hpp in the pinned revision. The mobile façade omits
// the desktop application's initialization of the project backup directory.
namespace Slic3r { void set_temporary_dir(const std::string &path); }
using namespace Slic3r::Mobile;

namespace {
NSString *text(const std::string &value) {
    return [NSString stringWithUTF8String:value.c_str()] ?: @"OrcaCore";
}
void report(NSError **error) {
    if (!error) return;
    NSString *detail = @"OrcaCore failed";
    try { throw; }
    catch (const std::exception &e) { detail = text(e.what()); }
    catch (...) {}
    *error = [NSError errorWithDomain:@"tech.g24.feresaslicer.orca" code:1
                            userInfo:@{NSLocalizedDescriptionKey: detail}];
}
NSArray<NSString *> *choices(Session &session, PresetKind kind) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (const auto &p : session.presets(kind))
        if (p.is_system && (kind == PresetKind::Printer || p.is_compatible))
            [names addObject:text(p.name)];
    return [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
void selectProfile(Session &session, PresetKind kind, NSString *name) {
    if (!name.length || ![choices(session,kind) containsObject:name] ||
        !session.select_preset(kind,name.UTF8String))
        throw std::runtime_error("Select a compatible printer, filament and process.");
}
// Drop undo snapshots and the previous toolpath between jobs.
void resetPlate(Session &session) {
    const auto old = session.current_plate();
    session.add_plate();
    if (!session.remove_plate(old)) throw std::runtime_error("Could not reset the print bed.");
}
void writeMesh(Session &session, const std::vector<ObjectInfo> &objects, NSURL *output) {
    // The viewer and the slicer consume the same normalized geometry. This also
    // prevents embedded project settings and custom G-code from overriding local presets.
    uint32_t count = 0;
    for (const auto &object : objects) {
        if (object.triangles > 2000000 - count) throw std::runtime_error("Too many triangles.");
        count += (uint32_t)object.triangles;
    }
    if (!count) throw std::runtime_error("No printable mesh in this file.");
    std::ofstream file;
    file.exceptions(std::ios::badbit | std::ios::failbit);
    file.open(output.fileSystemRepresentation, std::ios::binary | std::ios::trunc);
    char header[80] = "Feresa Slicer";
    file.write(header,80);
    file.write(reinterpret_cast<const char *>(&count),4);
    uint32_t written = 0;
    for (const auto &obj : objects) {
        const MeshData mesh = session.mesh(obj.id);
        if (mesh.triangles > 2000000 - written || mesh.positions.size()!=mesh.triangles*9 ||
            mesh.normals.size()!=mesh.positions.size()) throw std::runtime_error("Invalid mesh.");
        for (size_t i=0; i<mesh.positions.size(); i+=9) {
            for (size_t k=0; k<9; ++k)
                if (!std::isfinite(mesh.positions[i+k])) throw std::runtime_error("Invalid mesh coordinate.");
            file.write(reinterpret_cast<const char *>(&mesh.normals[i]),12);
            file.write(reinterpret_cast<const char *>(&mesh.positions[i]),36);
            file.write("\0\0",2);
        }
        written += (uint32_t)mesh.triangles;
    }
    if (!written) throw std::runtime_error("Empty mesh.");
    file.seekp(80);
    file.write(reinterpret_cast<const char *>(&written),4);
    file.close();
}
}

@implementation FeresaEngine {
    std::unique_ptr<Session> _session;
}
- (instancetype)initWithResources:(NSURL *)resources data:(NSURL *)data error:(NSError **)error {
    self = [super init];
    if (!self) return nil;
    try {
        Slic3r::set_temporary_dir(NSTemporaryDirectory().fileSystemRepresentation);
        set_directories(resources.fileSystemRepresentation,data.fileSystemRepresentation);
        _session = std::make_unique<Session>();
        _session->set_thread_limit(2);
        auto failure = _session->load_presets();
        if (!failure.empty()) throw std::runtime_error(failure);
        if (!choices(*_session,PresetKind::Printer).count) throw std::runtime_error("Missing printer profiles.");
        return self;
    } catch (...) { report(error); return nil; }
}
- (NSDictionary *)catalogForPrinter:(NSString *)printer error:(NSError **)error {
    try {
        auto &s = *_session;
        if (printer.length) selectProfile(s,PresetKind::Printer,printer);
        const auto bed = s.bed();
        double width = 0, depth = 0;
        if (!bed.shape.empty()) {
            auto min = bed.shape.front(), max = min;
            for (const auto &point: bed.shape) for (int i = 0; i < 2; ++i) {
                min[i] = std::min(min[i], point[i]);
                max[i] = std::max(max[i], point[i]);
            }
            width = max[0] - min[0];
            depth = max[1] - min[1];
        }
        return @{@"bed":@[@(width).stringValue,@(depth).stringValue], @"printers":choices(s,PresetKind::Printer), @"filaments":choices(s,PresetKind::Filament),
                 @"processes":choices(s,PresetKind::Process), @"version":@[text(core_version())]};
    } catch (...) { report(error); return nil; }
}
- (BOOL)convertModel:(NSURL *)model to:(NSURL *)output error:(NSError **)error {
    try {
        auto &s = *_session;
        resetPlate(s);
        auto objects = s.import(model.fileSystemRepresentation);
        if (objects.size()>1) s.arrange();
        writeMesh(s, objects, output);
        resetPlate(s);
        return YES;
    } catch (...) {
        report(error);
        [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
        return NO;
    }
}
- (NSDictionary *)sliceModels:(NSArray<NSURL *> *)models printer:(NSString *)printer
    filament:(NSString *)filament process:(NSString *)process options:(NSDictionary<NSString *,NSString *> *)options
    output:(NSURL *)output progress:(void (^)(NSInteger, NSString *))progress error:(NSError **)error {
    try {
        auto &s = *_session;
        resetPlate(s);
        selectProfile(s,PresetKind::Printer,printer);
        selectProfile(s,PresetKind::Filament,filament);
        selectProfile(s,PresetKind::Process,process);
        s.discard_modified_options(PresetKind::Process);
        for (NSString *key in options) {
            if (![@[@"layer_height",@"sparse_infill_density",@"enable_support",@"wall_loops"] containsObject:key] ||
                !s.set_option(key.UTF8String,options[key].UTF8String))
                throw std::runtime_error("Invalid slicing parameter: " + std::string(key.UTF8String));
        }
        for (NSURL *url in models) s.import(url.fileSystemRepresentation);
        if (s.objects().empty()) throw std::runtime_error("No model on the plate.");
        if (s.objects().size()>1) s.arrange();
        auto result = s.slice([progress](const Progress &p){ @autoreleasepool { progress(p.percent,text(p.message)); } });
        if (result.outcome!=SliceOutcome::Finished)
            throw std::runtime_error(result.error.empty() ? "Slicing did not finish." : result.error);
        NSMutableArray *warnings = [NSMutableArray array];
        for (const auto &w : result.warnings) {
            if (w.critical) throw std::runtime_error(w.text);
            [warnings addObject:text(w.text)];
        }
        s.export_gcode(output.fileSystemRepresentation);
        auto stats = s.statistics();
        if (!stats.layer_count || ![[NSFileManager defaultManager] fileExistsAtPath:output.path])
            throw std::runtime_error("No G-code generated.");
        resetPlate(s);
        return @{@"seconds":@(stats.print_time_s),@"grams":@(stats.filament_g),
                 @"layers":@(stats.layer_count),@"warnings":warnings};
    } catch (...) {
        report(error);
        [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
        return nil;
    }
}
@end
