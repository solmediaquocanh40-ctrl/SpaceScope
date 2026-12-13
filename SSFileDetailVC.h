#import <UIKit/UIKit.h>
#import "SSModels.h"

NS_ASSUME_NONNULL_BEGIN

// Trang chi tiet 1 file: xem truoc lon, vi tri chinh xac (duong dan day du +
// noi luu de hieu + album neu la anh thu vien), mo thu muc bang Filza,
// backup/xoa le. Goi onDeleted sau khi file da vao thung rac de man hinh
// truoc tu cap nhat danh sach.
@interface SSFileDetailVC : UITableViewController
@property (nonatomic, strong) SSFileItem *item;
@property (nonatomic, copy, nullable) void (^onDeleted)(SSFileItem *item);
- (instancetype)initWithItem:(SSFileItem *)item;
@end

NS_ASSUME_NONNULL_END
