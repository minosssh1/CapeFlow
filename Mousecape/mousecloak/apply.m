//
//  apply.m
//  Mousecape
//
//  Created by Alex Zielenski on 2/1/14.
//  Copyright (c) 2014 Alex Zielenski. All rights reserved.
//

#import "create.h"
#import "backup.h"
#import "restore.h"
#import "MCPrefs.h"
#import "NSBitmapImageRep+ColorSpace.h"

BOOL applyCursorForIdentifier(NSUInteger frameCount, CGFloat frameDuration, CGPoint hotSpot, CGSize size, NSArray *images, NSString *ident, NSUInteger repeatCount) {
    if (!ident || ident.length == 0 || ident.length > 256) {
        MMLog(BOLD RED "Invalid cursor identifier" RESET);
        return NO;
    }
    if (frameCount > 24 || frameCount < 1) {
        MMLog(BOLD RED "Frame count of %s out of range [1...24]", ident.UTF8String);
        return NO;
    }
    if (size.width <= 0 || size.width > 1024 || size.height <= 0 || size.height > 1024) {
        MMLog(BOLD RED "Invalid cursor size (%f, %f) for %s", size.width, size.height, ident.UTF8String);
        return NO;
    }
    if (isnan(hotSpot.x) || isnan(hotSpot.y) || isinf(hotSpot.x) || isinf(hotSpot.y)) {
        hotSpot = CGPointZero;
    }
    if (isnan(frameDuration) || isinf(frameDuration) || frameDuration <= 0.0) {
        frameDuration = 1.0;
    }
    if (!images || images.count == 0) {
        MMLog(BOLD RED "No valid images for cursor %s", ident.UTF8String);
        return NO;
    }

    char *identifier = (char *)ident.UTF8String;
    int seed = 0;
    CGError err = CGSRegisterCursorWithImages(CGSMainConnectionID(),
                                              identifier,
                                              true,
                                              true,
                                              size,
                                              hotSpot,
                                              frameCount,
                                              frameDuration,
                                              (__bridge CFArrayRef)images,
                                              &seed);
    
    return (err == kCGErrorSuccess);
}

BOOL applyCapeForIdentifier(NSDictionary *cursor, NSString *identifier, BOOL restore) {
    if (![cursor isKindOfClass:[NSDictionary class]] || ![identifier isKindOfClass:[NSString class]] || identifier.length == 0) {
        NSLog(@"bad cursor dictionary or identifier");
        return NO;
    }

    BOOL lefty = MCFlag(MCPreferencesHandednessKey);
    BOOL pointer = MCCursorIsPointer(identifier);
    
    id rawFC = cursor[MCCursorDictionaryFrameCountKey];
    id rawFD = cursor[MCCursorDictionaryFrameDuratiomKey];
    NSUInteger frameCount = [rawFC respondsToSelector:@selector(unsignedIntegerValue)] ? [rawFC unsignedIntegerValue] : 1;
    CGFloat frameDuration = [rawFD respondsToSelector:@selector(doubleValue)] ? [rawFD doubleValue] : 1.0;
    
    id rawHX = cursor[MCCursorDictionaryHotSpotXKey];
    id rawHY = cursor[MCCursorDictionaryHotSpotYKey];
    id rawPW = cursor[MCCursorDictionaryPointsWideKey];
    id rawPH = cursor[MCCursorDictionaryPointsHighKey];
    
    CGPoint hotSpot = CGPointMake([rawHX respondsToSelector:@selector(doubleValue)] ? [rawHX doubleValue] : 0,
                                  [rawHY respondsToSelector:@selector(doubleValue)] ? [rawHY doubleValue] : 0);
    CGSize size     = CGSizeMake([rawPW respondsToSelector:@selector(doubleValue)] ? [rawPW doubleValue] : 32,
                                 [rawPH respondsToSelector:@selector(doubleValue)] ? [rawPH doubleValue] : 32);
    
    id repsObj = cursor[MCCursorDictionaryRepresentationsKey];
    if (![repsObj isKindOfClass:[NSArray class]]) {
        return NO;
    }
    NSArray *reps = (NSArray *)repsObj;
    NSMutableArray *images  = [NSMutableArray array];

    if (lefty && !restore && pointer) {
        MMLog("Lefty mode for %s", identifier.UTF8String);
        hotSpot.x = size.width - hotSpot.x - 1;
    }

    for (id object in reps) {
        if (!object) continue;
        CFTypeRef cfObj = (__bridge CFTypeRef)object;
        CFTypeID type = CFGetTypeID(cfObj);
        NSBitmapImageRep *rep = nil;
        if (type == CGImageGetTypeID()) {
            rep = [[[NSBitmapImageRep alloc] initWithCGImage:(__bridge CGImageRef)object] autorelease];
        } else if ([object isKindOfClass:[NSData class]]) {
            rep = [[[NSBitmapImageRep alloc] initWithData:object] autorelease];
        } else {
            continue;
        }
        if (!rep || rep.pixelsWide <= 0 || rep.pixelsHigh <= 0) {
            continue;
        }
        rep = rep.retaggedSRGBSpace;
        if (!rep) continue;

        if (!lefty || restore || !pointer) {
            if (type == CGImageGetTypeID()) {
                images[images.count] = object;
                continue;
            }
            
            CGImageRef cgImage = [rep CGImage];
            if (cgImage) {
                images[images.count] = (__bridge id)cgImage;
            }
            
        } else {
            NSBitmapImageRep *newRep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                               pixelsWide:rep.pixelsWide
                                                                               pixelsHigh:rep.pixelsHigh
                                                                            bitsPerSample:8
                                                                          samplesPerPixel:4
                                                                                 hasAlpha:YES
                                                                                 isPlanar:NO
                                                                           colorSpaceName:NSCalibratedRGBColorSpace
                                                                              bytesPerRow:4 * rep.pixelsWide
                                                                             bitsPerPixel:32] autorelease];
            if (!newRep) continue;
            NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:newRep];
            [NSGraphicsContext saveGraphicsState];
            [NSGraphicsContext setCurrentContext:ctx];
            NSAffineTransform *transform = [NSAffineTransform transform];
            [transform translateXBy:rep.pixelsWide yBy:0];
            [transform scaleXBy:-1 yBy:1];
            [transform concat];

            [rep drawInRect:NSMakeRect(0, 0, rep.pixelsWide, rep.pixelsHigh)
                   fromRect:NSZeroRect
                  operation:NSCompositingOperationSourceOver
                   fraction:1.0
             respectFlipped:NO
                      hints:nil];
            [NSGraphicsContext restoreGraphicsState];
            CGImageRef newCgImage = [newRep CGImage];
            if (newCgImage) {
                images[images.count] = (__bridge id)newCgImage;
            }
        }
    }
    
    if (images.count == 0) {
        return NO;
    }

    return applyCursorForIdentifier(frameCount, frameDuration, hotSpot, size, images, identifier, 0);
}

BOOL applyCape(NSDictionary *dictionary) {
    if (![dictionary isKindOfClass:[NSDictionary class]]) {
        MMLog(BOLD RED "Invalid cape dictionary" RESET);
        return NO;
    }
    @autoreleasepool {
        NSDictionary *cursors = dictionary[MCCursorDictionaryCursorsKey];
        if (![cursors isKindOfClass:[NSDictionary class]] || cursors.count == 0) {
            MMLog(BOLD RED "Cape contains no valid cursors" RESET);
            return NO;
        }
        NSString *name = dictionary[MCCursorDictionaryCapeNameKey] ?: @"Unknown";
        NSNumber *version = dictionary[MCCursorDictionaryCapeVersionKey] ?: @1.0;
        
        resetAllCursors();
        backupAllCursors();
        
        MMLog("Applying cape: %s %.02f", name.UTF8String, version.floatValue);
        
        for (id rawKey in cursors) {
            if (![rawKey isKindOfClass:[NSString class]]) continue;
            NSString *key = (NSString *)rawKey;
            NSDictionary *cape = cursors[key];
            if (![cape isKindOfClass:[NSDictionary class]]) continue;
            MMLog("Hooking for %s", key.UTF8String);
            
            BOOL success = applyCapeForIdentifier(cape, key, NO);
            if (!success) {
                MMLog(BOLD RED "Failed to hook identifier %s for some unknown reason. Bailing out..." RESET, key.UTF8String);
                return NO;
            }
        }
        
        id appliedIdentifier = dictionary[MCCursorDictionaryIdentifierKey];
        if ([appliedIdentifier isKindOfClass:[NSString class]]) {
            MCSetDefault(appliedIdentifier, MCPreferencesAppliedCursorKey);
        }
        
        MMLog(BOLD GREEN "Applied %s successfully!" RESET, name.UTF8String);
        
        return YES;
    }
}

BOOL applyCapeAtPath(NSString *path) {
    if (!path || path.length == 0) return NO;
    NSDictionary *cape = [NSDictionary dictionaryWithContentsOfFile:path];
    if (cape && [cape isKindOfClass:[NSDictionary class]])
        return applyCape(cape);
    MMLog(BOLD RED "Could not find valid file at %s to apply" RESET, path.UTF8String);
    return NO;
}
