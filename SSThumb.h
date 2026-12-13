#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "SSModels.h"

NS_ASSUME_NONNULL_BEGIN

// Anh thu nho cho file xem truoc duoc (anh/video/PDF): tao o luong nen, co
// cache, cat vuong de hang danh sach khong bi giat khung khi anh nap xong.
@interface SSThumb : NSObject

// File nay co the hien anh thu nho/xem truoc khong (theo loai + duoi file).
+ (BOOL)canPreviewItem:(SSFileItem *)item;
// Gan anh thu nho vao cell.imageView cua 1 o file (tu xu ly tai nen va tranh
// nham anh khi o bi tai su dung luc cuon danh sach).
+ (void)applyThumbnailToCell:(UITableViewCell *)cell item:(SSFileItem *)item;
// Xoa anh thu nho khoi o (cho o trang thai rong/khong phai file).
+ (void)clearThumbnailForCell:(UITableViewCell *)cell;
// Tai anh xem truoc ti le that (toi da 1000 px) cho trang chi tiet file.
+ (void)loadPreviewForItem:(SSFileItem *)item completion:(void (^)(UIImage * _Nullable image))completion;

@end

NS_ASSUME_NONNULL_END
