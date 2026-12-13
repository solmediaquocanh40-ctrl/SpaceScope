#import "SSThumb.h"
#import <ImageIO/ImageIO.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>

static const void *kSSThumbPathKey = &kSSThumbPathKey;
static const NSInteger kListThumbPixels = 132; // 44 pt @3x

@interface SSThumb ()
+ (NSCache *)imageCache;
+ (BOOL)isImageExt:(NSString *)ext;
+ (BOOL)isVideoExt:(NSString *)ext;
+ (UIImage *)placeholderImage;
+ (UIImage *)fallbackImageForExt:(NSString *)ext;
+ (void)loadSquareThumbForItem:(SSFileItem *)item completion:(void (^)(UIImage * _Nullable image))completion;
+ (UIImage *)generateSquareThumbForItem:(SSFileItem *)item;
+ (UIImage *)imageThumbnailForPath:(NSString *)path maxPixel:(NSInteger)maxPixel;
+ (UIImage *)videoImageForPath:(NSString *)path badge:(NSString * _Nullable * _Nullable)badge;
+ (UIImage *)pdfImageForPath:(NSString *)path maxPixel:(NSInteger)maxPixel;
+ (UIImage *)squareImageFrom:(UIImage *)src badge:(nullable NSString *)badge;
@end

@implementation SSThumb

+ (NSCache *)imageCache {
    static NSCache *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSCache alloc] init];
        cache.totalCostLimit = 24 * 1024 * 1024;
    });
    return cache;
}

+ (BOOL)isImageExt:(NSString *)ext {
    static NSSet *set = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithObjects:@"jpg", @"jpeg", @"heic", @"heif", @"png", @"gif", @"webp", @"bmp", @"tif", @"tiff", nil];
    });
    return [set containsObject:ext];
}

+ (BOOL)isVideoExt:(NSString *)ext {
    static NSSet *set = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithObjects:@"mp4", @"mov", @"m4v", @"3gp", nil];
    });
    return [set containsObject:ext];
}

+ (BOOL)canPreviewItem:(SSFileItem *)item {
    NSString *ext = [[item.path pathExtension] lowercaseString];
    if ([self isImageExt:ext] || [self isVideoExt:ext]) return YES;
    if ([ext isEqualToString:@"pdf"]) return YES;
    return item.kind == SSItemKindPhoto || item.kind == SSItemKindVideo;
}

#pragma mark - Gan vao o danh sach

+ (void)applyThumbnailToCell:(UITableViewCell *)cell item:(SSFileItem *)item {
    if (![self canPreviewItem:item]) {
        [self clearThumbnailForCell:cell];
        return;
    }
    objc_setAssociatedObject(cell, kSSThumbPathKey, item.path, OBJC_ASSOCIATION_COPY_NONATOMIC);
    cell.imageView.image = [self placeholderImage];
    cell.imageView.layer.cornerRadius = 6;
    cell.imageView.clipsToBounds = YES;
    cell.imageView.contentMode = UIViewContentModeScaleAspectFill;
    [self loadSquareThumbForItem:item completion:^(UIImage *img) {
        NSString *cur = objc_getAssociatedObject(cell, kSSThumbPathKey);
        if (![cur isEqualToString:item.path]) return; // o da bi tai su dung cho file khac
        cell.imageView.image = img ?: [self fallbackImageForExt:[[item.path pathExtension] lowercaseString]];
        [cell setNeedsLayout];
    }];
}

+ (void)clearThumbnailForCell:(UITableViewCell *)cell {
    objc_setAssociatedObject(cell, kSSThumbPathKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    cell.imageView.image = nil;
}

+ (UIImage *)placeholderImage {
    static UIImage *img = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CGFloat side = kListThumbPixels;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 1.0);
        [[UIColor colorWithWhite:0.92 alpha:1.0] setFill];
        UIRectFill(CGRectMake(0, 0, side, side));
        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

+ (UIImage *)fallbackImageForExt:(NSString *)ext {
    NSString *key = [@"fallback:" stringByAppendingString:ext];
    UIImage *cached = [[self imageCache] objectForKey:key];
    if (cached) return cached;
    CGFloat side = kListThumbPixels;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 1.0);
    [[UIColor colorWithWhite:0.83 alpha:1.0] setFill];
    UIRectFill(CGRectMake(0, 0, side, side));
    NSString *t = ext.length > 0 ? [ext uppercaseString] : @"FILE";
    NSDictionary *attrs = @{NSFontAttributeName: [UIFont boldSystemFontOfSize:30],
                            NSForegroundColorAttributeName: [UIColor colorWithWhite:0.45 alpha:1.0]};
    CGSize ts = [t sizeWithAttributes:attrs];
    [t drawAtPoint:CGPointMake((side - ts.width) / 2, (side - ts.height) / 2) withAttributes:attrs];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (img) [[self imageCache] setObject:img forKey:key cost:1024];
    return img;
}

#pragma mark - Tao anh thu nho

+ (void)loadSquareThumbForItem:(SSFileItem *)item completion:(void (^)(UIImage * _Nullable))completion {
    UIImage *cached = [[self imageCache] objectForKey:item.path];
    if (cached) { completion(cached); return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *img = [self generateSquareThumbForItem:item];
        if (img) {
            NSUInteger cost = (NSUInteger)(img.size.width * img.size.height * 4);
            [[self imageCache] setObject:img forKey:item.path cost:cost];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(img); });
    });
}

+ (void)loadPreviewForItem:(SSFileItem *)item completion:(void (^)(UIImage * _Nullable))completion {
    NSString *key = [@"preview:" stringByAppendingString:item.path];
    UIImage *cached = [[self imageCache] objectForKey:key];
    if (cached) { completion(cached); return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *ext = [[item.path pathExtension] lowercaseString];
        UIImage *img = nil;
        if ([ext isEqualToString:@"pdf"]) img = [self pdfImageForPath:item.path maxPixel:1000];
        else if ([self isVideoExt:ext] || item.kind == SSItemKindVideo) img = [self videoImageForPath:item.path badge:nil];
        else img = [self imageThumbnailForPath:item.path maxPixel:1000];
        if (img) {
            NSUInteger cost = (NSUInteger)(img.size.width * img.size.height * 4);
            [[self imageCache] setObject:img forKey:key cost:cost];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(img); });
    });
}

+ (UIImage *)generateSquareThumbForItem:(SSFileItem *)item {
    NSString *ext = [[item.path pathExtension] lowercaseString];
    UIImage *src = nil;
    NSString *badge = nil;
    if ([ext isEqualToString:@"pdf"]) src = [self pdfImageForPath:item.path maxPixel:512];
    else if ([self isVideoExt:ext] || item.kind == SSItemKindVideo) src = [self videoImageForPath:item.path badge:&badge];
    else src = [self imageThumbnailForPath:item.path maxPixel:512];
    if (!src) return nil;
    return [self squareImageFrom:src badge:badge];
}

+ (UIImage *)imageThumbnailForPath:(NSString *)path maxPixel:(NSInteger)maxPixel {
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!src) return nil;
    NSDictionary *opts = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                           (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                           (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(maxPixel)};
    CGImageRef img = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
    CFRelease(src);
    if (!img) return nil;
    UIImage *out = [UIImage imageWithCGImage:img];
    CGImageRelease(img);
    return out;
}

+ (UIImage *)videoImageForPath:(NSString *)path badge:(NSString * _Nullable * _Nullable)badge {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    AVAssetImageGenerator *gen = [[AVAssetImageGenerator alloc] initWithAsset:asset];
    gen.appliesPreferredTrackTransform = YES;
    gen.maximumSize = CGSizeMake(512, 512);
    gen.requestedTimeToleranceBefore = CMTimeMake(1, 2);
    gen.requestedTimeToleranceAfter = CMTimeMake(2, 1);
    NSError *err = nil;
    CGImageRef img = [gen copyCGImageAtTime:CMTimeMakeWithSeconds(1.0, 600) actualTime:NULL error:&err];
    if (!img) img = [gen copyCGImageAtTime:kCMTimeZero actualTime:NULL error:&err];
    if (!img) return nil;
    UIImage *out = [UIImage imageWithCGImage:img];
    CGImageRelease(img);
    if (badge) {
        NSTimeInterval dur = CMTimeGetSeconds(asset.duration);
        if (dur > 0 && isfinite(dur)) {
            NSInteger t = (NSInteger)dur;
            *badge = [NSString stringWithFormat:@"%ld:%02ld", (long)(t / 60), (long)(t % 60)];
        }
    }
    return out;
}

+ (UIImage *)pdfImageForPath:(NSString *)path maxPixel:(NSInteger)maxPixel {
    CGPDFDocumentRef doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    if (!doc) return nil;
    UIImage *out = nil;
    CGPDFPageRef page = CGPDFDocumentGetPage(doc, 1);
    if (page) {
        CGRect box = CGPDFPageGetBoxRect(page, kCGPDFMediaBox);
        if (box.size.width > 0 && box.size.height > 0) {
            CGFloat scale = (CGFloat)maxPixel / MAX(box.size.width, box.size.height);
            CGSize size = CGSizeMake(MAX(1, box.size.width * scale), MAX(1, box.size.height * scale));
            UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
            CGContextRef ctx = UIGraphicsGetCurrentContext();
            [[UIColor whiteColor] setFill];
            CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));
            CGContextTranslateCTM(ctx, 0, size.height);
            CGContextScaleCTM(ctx, scale, -scale);
            CGContextDrawPDFPage(ctx, page);
            out = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        }
    }
    CGPDFDocumentRelease(doc);
    return out;
}

// Cat anh thanh hinh vuong (aspect-fill) de moi hang co cung 1 kich thuoc;
// video co them nhan thoi luong ve thang len goc duoi phai.
+ (UIImage *)squareImageFrom:(UIImage *)src badge:(nullable NSString *)badge {
    CGFloat side = kListThumbPixels;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 1.0);
    CGSize sz = src.size;
    CGFloat scale = MAX(side / sz.width, side / sz.height);
    CGRect r = CGRectMake((side - sz.width * scale) / 2, (side - sz.height * scale) / 2,
                          sz.width * scale, sz.height * scale);
    [src drawInRect:r];
    if (badge.length > 0) {
        NSString *text = [NSString stringWithFormat:@"▶ %@", badge];
        NSDictionary *attrs = @{NSFontAttributeName: [UIFont boldSystemFontOfSize:30],
                                NSForegroundColorAttributeName: [UIColor whiteColor]};
        CGSize ts = [text sizeWithAttributes:attrs];
        CGRect pill = CGRectMake(side - ts.width - 24, side - ts.height - 18, ts.width + 16, ts.height + 10);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(ctx, [[UIColor blackColor] colorWithAlphaComponent:0.65].CGColor);
        [[UIBezierPath bezierPathWithRoundedRect:pill cornerRadius:9] fill];
        [text drawAtPoint:CGPointMake(pill.origin.x + 8, pill.origin.y + 5) withAttributes:attrs];
    }
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

@end
