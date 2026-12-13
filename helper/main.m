// spacescopehelper — cong cu chay quyen root (setuid, cap boi postinst) cua SpaceScope.
//
// Ly do ton tai: app SpaceScope chay quyen nguoi dung mobile nen iOS KHONG cho
// liet ke/duyet thu muc container cua cac app khac (/var/mobile/Containers/...),
// lam tab Ung dung trong 1.0.0–1.2.0 luon rong. Helper nay chay quyen root de
// quet cac container do roi ghi 1 file bao cao plist co dinh vao
// /var/mobile/Documents/SpaceScope/container-report.plist cho app doc.
//
// Be mat an toan: helper KHONG nhan tham so, KHONG doc lenh/yeu cau tu bat ky
// file nao, chi ghi dung 1 file bao cao o duong dan co dinh. No chi DOC cay
// thu muc container va cong kich thuoc file — khong sua/xoa bat cu thu gi.
#import <Foundation/Foundation.h>
#include <dirent.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static const char *kReportDir = "/var/mobile/Documents/SpaceScope";
static const char *kReportName = "container-report.plist";
static const int64_t kLargeBytes = 5LL * 1024 * 1024;
static const NSUInteger kTopCap = 15;
static const NSUInteger kLargeCap = 300;

typedef struct {
    int64_t total;
    int64_t cache;
    int64_t tmp;
    int64_t docs;
    int64_t files;
    int64_t errors;
} WalkStats;

static NSMutableArray *gTop;   // dict {p,s,m} — toi da kTopCap muc, giam dan theo s
static NSMutableArray *gLarge; // dict {p,s,m} — cac file >= kLargeBytes

static void ConsiderFile(NSString *path, int64_t size, int64_t mtime) {
    if (size >= kLargeBytes) {
        [gLarge addObject:@{@"p": path, @"s": @(size), @"m": @(mtime)}];
    }
    if (gTop.count < kTopCap || size > [[[gTop lastObject] objectForKey:@"s"] longLongValue]) {
        NSDictionary *e = @{@"p": path, @"s": @(size), @"m": @(mtime)};
        NSUInteger i = 0;
        while (i < gTop.count && [[[gTop objectAtIndex:i] objectForKey:@"s"] longLongValue] >= size) i++;
        [gTop insertObject:e atIndex:i];
        if (gTop.count > kTopCap) [gTop removeLastObject];
    }
}

// Duyet de quy bang POSIX: khong di theo symlink, chi cong file thuong.
static void Walk(const char *root, NSString *nsRoot, WalkStats *st, BOOL collect) {
    DIR *d = opendir(root);
    if (!d) { st->errors++; return; }
    struct dirent *de;
    while ((de = readdir(d)) != NULL) {
        if (de->d_name[0] == '.' && (de->d_name[1] == 0 || (de->d_name[1] == '.' && de->d_name[2] == 0))) continue;
        char full[PATH_MAX];
        snprintf(full, sizeof(full), "%s/%s", root, de->d_name);
        struct stat sb;
        if (lstat(full, &sb) != 0) { st->errors++; continue; }
        if (S_ISLNK(sb.st_mode)) continue;
        if (S_ISDIR(sb.st_mode)) { Walk(full, nsRoot, st, collect); continue; }
        if (!S_ISREG(sb.st_mode)) continue;
        int64_t size = (int64_t)sb.st_size;
        st->total += size;
        st->files++;
        if (!collect) continue;
        NSString *path = [NSString stringWithUTF8String:full];
        NSString *rel = [path substringFromIndex:nsRoot.length];
        if ([rel hasPrefix:@"/Library/Caches/"]) st->cache += size;
        else if ([rel hasPrefix:@"/tmp/"]) st->tmp += size;
        else if ([rel hasPrefix:@"/Documents/"]) st->docs += size;
        ConsiderFile(path, size, (int64_t)sb.st_mtime);
    }
    closedir(d);
}

int main(int argc, char *argv[]) {
    (void)argc; (void)argv; // co tinh khong dung tham so nao
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [NSString stringWithUTF8String:kReportDir];
        BOOL dirExisted = [fm fileExistsAtPath:dir];
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];

        NSMutableArray *dataOut = [NSMutableArray array];
        NSMutableArray *bundleOut = [NSMutableArray array];
        NSMutableArray *groupOut = [NSMutableArray array];
        int64_t totalErrors = 0;

        // 1) Container du lieu cua tung app
        NSString *dataBase = @"/var/mobile/Containers/Data/Application";
        for (NSString *entry in [fm contentsOfDirectoryAtPath:dataBase error:nil]) {
            @autoreleasepool {
                NSString *container = [dataBase stringByAppendingPathComponent:entry];
                BOOL isDir = NO;
                if (![fm fileExistsAtPath:container isDirectory:&isDir] || !isDir) continue;
                NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:
                    [container stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"]];
                NSString *bid = meta[@"MCMMetadataIdentifier"];
                if (bid.length == 0) bid = entry;
                if ([bid isEqualToString:@"com.anhdang.spacescope"]) continue;
                WalkStats st = {0};
                gTop = [NSMutableArray array];
                gLarge = [NSMutableArray array];
                Walk([container fileSystemRepresentation], container, &st, YES);
                totalErrors += st.errors;
                [gLarge sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                    return [b[@"s"] compare:a[@"s"]];
                }];
                if (gLarge.count > kLargeCap) [gLarge removeObjectsInRange:NSMakeRange(kLargeCap, gLarge.count - kLargeCap)];
                [dataOut addObject:@{@"bid": bid, @"path": container,
                                     @"total": @(st.total), @"cache": @(st.cache), @"tmp": @(st.tmp),
                                     @"docs": @(st.docs), @"files": @(st.files),
                                     @"top": [gTop copy], @"large": [gLarge copy]}];
                gTop = nil;
                gLarge = nil;
            }
        }

        // 2) Goi cai dat (.app) cua tung app
        NSString *bundleBase = @"/var/mobile/Containers/Bundle/Application";
        for (NSString *entry in [fm contentsOfDirectoryAtPath:bundleBase error:nil]) {
            @autoreleasepool {
                NSString *dirPath = [bundleBase stringByAppendingPathComponent:entry];
                for (NSString *sub in [fm contentsOfDirectoryAtPath:dirPath error:nil]) {
                    if (![sub hasSuffix:@".app"]) continue;
                    NSString *appPath = [dirPath stringByAppendingPathComponent:sub];
                    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
                        [appPath stringByAppendingPathComponent:@"Info.plist"]];
                    NSString *bid = info[@"CFBundleIdentifier"];
                    if (bid.length == 0 || [bid isEqualToString:@"com.anhdang.spacescope"]) continue;
                    WalkStats st = {0};
                    Walk([appPath fileSystemRepresentation], appPath, &st, NO);
                    totalErrors += st.errors;
                    if (st.total > 0) [bundleOut addObject:@{@"bid": bid, @"path": appPath, @"total": @(st.total)}];
                }
            }
        }

        // 3) Container dung chung (AppGroup) — chi lay tong dung luong
        NSString *groupBase = @"/var/mobile/Containers/Shared/AppGroup";
        for (NSString *entry in [fm contentsOfDirectoryAtPath:groupBase error:nil]) {
            @autoreleasepool {
                NSString *full = [groupBase stringByAppendingPathComponent:entry];
                BOOL isDir = NO;
                if (![fm fileExistsAtPath:full isDirectory:&isDir] || !isDir) continue;
                NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:
                    [full stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"]];
                NSString *gid = meta[@"MCMMetadataIdentifier"] ?: entry;
                WalkStats st = {0};
                Walk([full fileSystemRepresentation], full, &st, NO);
                totalErrors += st.errors;
                if (st.total > 0) [groupOut addObject:@{@"id": gid, @"total": @(st.total)}];
            }
        }

        NSDictionary *report = @{@"version": @"1.2.2",
                                 @"generatedAt": @([[NSDate date] timeIntervalSince1970]),
                                 @"euid": @((int)geteuid()),
                                 @"data": dataOut, @"bundles": bundleOut, @"groups": groupOut,
                                 @"stats": @{@"containers": @(dataOut.count), @"bundles": @(bundleOut.count),
                                             @"groups": @(groupOut.count), @"errors": @(totalErrors)}};
        NSData *bin = [NSPropertyListSerialization dataWithPropertyList:report
                                                                 format:NSPropertyListBinaryFormat_v1_0
                                                                options:0 error:nil];
        if (!bin) { fprintf(stderr, "spacescopehelper: khong tao duoc bao cao\n"); return 1; }
        NSString *finalPath = [dir stringByAppendingPathComponent:[NSString stringWithUTF8String:kReportName]];
        NSString *tmpPath = [finalPath stringByAppendingString:@".tmp"];
        if (![bin writeToFile:tmpPath atomically:NO]) { fprintf(stderr, "spacescopehelper: khong ghi duoc file tam\n"); return 1; }
        [fm removeItemAtPath:finalPath error:nil];
        if (![fm moveItemAtPath:tmpPath toPath:finalPath error:nil]) { fprintf(stderr, "spacescopehelper: khong doi ten duoc bao cao\n"); return 1; }
        // App chay quyen mobile (uid 501) phai doc duoc bao cao va dung chung thu muc.
        if (geteuid() == 0) {
            chown([finalPath fileSystemRepresentation], 501, 501);
            chmod([finalPath fileSystemRepresentation], 0644);
            if (!dirExisted) {
                chown([dir fileSystemRepresentation], 501, 501);
                chmod([dir fileSystemRepresentation], 0755);
            }
        }
        printf("spacescopehelper: %lu container du lieu, %lu goi app, %lu nhom chung, %lld loi quet\n",
               (unsigned long)dataOut.count, (unsigned long)bundleOut.count,
               (unsigned long)groupOut.count, totalErrors);
        return 0;
    }
}
