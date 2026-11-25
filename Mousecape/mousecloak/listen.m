//
//  listen.m
//  Mousecape
//
//  Created by Alex Zielenski on 2/1/14.
//  Copyright (c) 2014 Alex Zielenski. All rights reserved.
//

#import "listen.h"
#import "apply.h"
#import <SystemConfiguration/SystemConfiguration.h>
#import "MCPrefs.h"
#import "CGSCursor.h"
#import <Cocoa/Cocoa.h>
#import "scale.h"

NSString *appliedCapePathForUser(NSString *user) {
    if (!user || user.length == 0) return nil;
    NSString *home = NSHomeDirectoryForUser(user);
    if (!home) return nil;
    CFPreferencesAppSynchronize((CFStringRef)kMCDomain);
    id identVal = MCDefault(MCPreferencesAppliedCursorKey);
    if (!identVal) {
        identVal = MCDefaultFor(@"MCAppliedCursor", user, (NSString *)kCFPreferencesCurrentHost);
    }
    if (![identVal isKindOfClass:[NSString class]] || [identVal length] == 0) {
        return nil;
    }
    NSString *ident = (NSString *)identVal;
    
    // Sanitize ident to avoid path traversal
    NSMutableString *safeIdent = [NSMutableString string];
    NSCharacterSet *safeChars = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"];
    for (NSUInteger i = 0; i < ident.length; i++) {
        unichar c = [ident characterAtIndex:i];
        if ([safeChars characterIsMember:c]) {
            [safeIdent appendFormat:@"%C", c];
        }
    }
    while ([safeIdent hasPrefix:@"."] || [safeIdent hasPrefix:@"-"]) {
        [safeIdent deleteCharactersInRange:NSMakeRange(0, 1)];
    }
    if (safeIdent.length == 0) return nil;
    
    NSString *capesDir = [[home stringByAppendingPathComponent:@"Library/Application Support/Mousecape/capes"] stringByStandardizingPath];
    NSString *capePath = [[[capesDir stringByAppendingPathComponent:safeIdent] stringByAppendingPathExtension:@"cape"] stringByStandardizingPath];
    
    if (![capePath hasPrefix:capesDir]) {
        return nil;
    }
    return capePath;
}

static void UserSpaceChanged(SCDynamicStoreRef	store, CFArrayRef changedKeys, void *info) {
    CFStringRef currentConsoleUser = SCDynamicStoreCopyConsoleUser(store, NULL, NULL);
    
    MMLog("Current user is %s", [(__bridge NSString *)currentConsoleUser UTF8String]);
    
    if (!currentConsoleUser || CFEqual(currentConsoleUser, CFSTR("loginwindow"))) {
        return;
    }
    
    NSString *appliedPath = appliedCapePathForUser((NSString *)currentConsoleUser);
    MMLog(BOLD GREEN "User Space Changed to %s, applying cape..." RESET, [(__bridge NSString *)currentConsoleUser UTF8String]);
    if (!applyCapeAtPath(appliedPath)) {
        MMLog(BOLD RED "Application of cape failed" RESET);
    }
    
    setCursorScale(defaultCursorScale());
    
    CFRelease(currentConsoleUser);
}

void reconfigurationCallback(CGDirectDisplayID display,
    	CGDisplayChangeSummaryFlags flags,
    	void *userInfo) {
    MMLog("Reconfigure user space");
    applyCapeAtPath(appliedCapePathForUser(NSUserName()));
    float scale;
    CGSGetCursorScale(CGSMainConnectionID(), &scale);
    CGSSetCursorScale(CGSMainConnectionID(), scale + .3);
    CGSSetCursorScale(CGSMainConnectionID(), scale);
}


void listener(void) {
    SCDynamicStoreRef store = SCDynamicStoreCreate(NULL, CFSTR("com.apple.dts.ConsoleUser"), UserSpaceChanged, NULL);
    assert(store != NULL);
    
    CFStringRef key = SCDynamicStoreKeyCreateConsoleUser(NULL);
    assert(key != NULL);
    
    CFArrayRef keys = CFArrayCreate(NULL, (const void **)&key, 1, &kCFTypeArrayCallBacks);
    assert(keys != NULL);
    
    Boolean success = SCDynamicStoreSetNotificationKeys(store, keys, NULL);
    assert(success);
    
    NSApplicationLoad();
    CGDisplayRegisterReconfigurationCallback(reconfigurationCallback, NULL);
    MMLog(BOLD CYAN "Listening for Display changes" RESET);
    
    CFRunLoopSourceRef rls = SCDynamicStoreCreateRunLoopSource(NULL, store, 0);
    assert(rls != NULL);
    MMLog(BOLD CYAN "Listening for User changes" RESET);
    
    // Apply the cape for the user on load
    applyCapeAtPath(appliedCapePathForUser(NSUserName()));
    setCursorScale(defaultCursorScale());
    
    CFRunLoopAddSource(CFRunLoopGetCurrent(), rls, kCFRunLoopDefaultMode);
    CFRunLoopRun();

    // Cleanup
    CFRunLoopSourceInvalidate(rls);
    CFRelease(rls);
    CFRelease(keys);
    CFRelease(key);
    CFRelease(store);
}