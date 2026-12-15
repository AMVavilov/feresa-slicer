// SPDX-License-Identifier: AGPL-3.0-only
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// All calls must go through the same serial executor. No UIKit or Swift types cross the C++ boundary.
@interface FeresaEngine : NSObject
- (nullable instancetype)initWithResources:(NSURL *)resources data:(NSURL *)data error:(NSError **)error;
- (nullable NSDictionary<NSString *, NSArray<NSString *> *> *)catalogForPrinter:(NSString *)printer
     error:(NSError **)error NS_SWIFT_NAME(catalog(printer:));
- (BOOL)convertModel:(NSURL *)model to:(NSURL *)output error:(NSError **)error
    NS_SWIFT_NAME(convert(model:to:));
- (nullable NSDictionary<NSString *, id> *)sliceModels:(NSArray<NSURL *> *)models
    printer:(NSString *)printer filament:(NSString *)filament process:(NSString *)process
    options:(NSDictionary<NSString *, NSString *> *)options output:(NSURL *)output
    progress:(void (^)(NSInteger, NSString *))progress error:(NSError **)error
    NS_SWIFT_NAME(slice(models:printer:filament:process:options:output:progress:));
@end
NS_ASSUME_NONNULL_END
