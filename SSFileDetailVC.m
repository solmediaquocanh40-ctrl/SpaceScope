#import "SSFileDetailVC.h"
#import "SSUtil.h"
#import "SSLog.h"
#import "SSThumb.h"
#import <Photos/Photos.h>
#import <AVFoundation/AVFoundation.h>
#import <QuickLook/QuickLook.h>

@interface SSFileDetailVC () <QLPreviewControllerDataSource>
@property (nonatomic, assign) BOOL hasPreview;
@property (nonatomic, strong, nullable) UIImage *previewImage;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *infoRows;
@property (nonatomic, strong) NSArray<NSString *> *actions;
@property (nonatomic, strong, nullable) NSArray<NSString *> *albums;
@property (nonatomic, assign) BOOL albumsLoaded;
@property (nonatomic, copy, nullable) NSString *videoDetail;
@property (nonatomic, assign) NSInteger pathRowIndex;
- (NSInteger)infoSection;
- (NSInteger)actionsSection;
- (void)rebuildInfoRows;
- (void)rebuildActions;
- (NSString *)titleForAction:(NSString *)action;
- (void)loadPreview;
- (void)loadAlbumsIfPhoto;
- (void)loadVideoInfoIfVideo;
- (void)openQuickLook;
- (void)openInFilza;
- (void)openPhotosApp;
- (void)backupItem;
- (void)copyPath;
- (void)trashItemTapped;
- (void)doTrashWithOverride:(BOOL)override;
- (void)shareZipAtPath:(NSString *)zipPath;
- (void)showMessage:(NSString *)title message:(NSString *)message;
@end

@implementation SSFileDetailVC

- (instancetype)initWithItem:(SSFileItem *)item {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _item = item;
        _infoRows = [NSMutableArray array];
        _actions = @[];
        _pathRowIndex = -1;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [SSUtil applyThemeToViewController:self];
    self.title = self.item.name;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56;
    self.hasPreview = [SSThumb canPreviewItem:self.item];
    [self rebuildInfoRows];
    [self rebuildActions];
    if (self.hasPreview) [self loadPreview];
    [self loadAlbumsIfPhoto];
    [self loadVideoInfoIfVideo];
}

- (NSInteger)infoSection { return self.hasPreview ? 1 : 0; }
- (NSInteger)actionsSection { return self.hasPreview ? 2 : 1; }

#pragma mark - Du lieu hien thi

- (void)rebuildInfoRows {
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
    SSFileItem *it = self.item;
    [rows addObject:@{@"label": @"Tên file", @"value": it.name}];
    [rows addObject:@{@"label": @"Dung lượng", @"value": [SSUtil formatBytes:it.size]}];
    [rows addObject:@{@"label": @"Loại", @"value": [it kindLabel]}];
    [rows addObject:@{@"label": @"Mức an toàn", @"value": [it levelLabel]}];
    [rows addObject:@{@"label": @"Vị trí", @"value": [SSUtil locationDescriptionForItem:it]}];
    [rows addObject:@{@"label": @"Thư mục chứa", @"value": [it.path stringByDeletingLastPathComponent]}];
    self.pathRowIndex = (NSInteger)rows.count;
    [rows addObject:@{@"label": @"Đường dẫn đầy đủ (chạm để sao chép)", @"value": it.path}];
    NSString *owner = it.ownerName.length > 0 ? it.ownerName : (it.appName.length > 0 ? it.appName : @"");
    if (owner.length > 0) [rows addObject:@{@"label": @"Thuộc về", @"value": owner}];
    if (it.ownerPackage.length > 0) [rows addObject:@{@"label": @"Gói (dpkg)", @"value": it.ownerPackage}];
    if (it.note.length > 0) [rows addObject:@{@"label": @"Ghi chú", @"value": it.note}];
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"dd/MM/yyyy HH:mm";
    if (it.created) [rows addObject:@{@"label": @"Tạo lúc", @"value": [fmt stringFromDate:it.created]}];
    if (it.modified) [rows addObject:@{@"label": @"Sửa đổi", @"value": [fmt stringFromDate:it.modified]}];
    if (it.inLibrary || [it.path hasPrefix:@"/var/mobile/Media/DCIM"]) {
        NSString *alb = !self.albumsLoaded ? @"Đang tra album…"
            : (self.albums.count > 0 ? [self.albums componentsJoinedByString:@", "] : @"Không thuộc album nào (hoặc chưa cấp quyền Ảnh)");
        [rows addObject:@{@"label": @"Album chứa ảnh này", @"value": alb}];
    }
    if (it.kind == SSItemKindVideo) {
        [rows addObject:@{@"label": @"Thời lượng • độ phân giải", @"value": self.videoDetail ?: @"Đang đọc…"}];
    }
    self.infoRows = rows;
}

- (void)rebuildActions {
    NSMutableArray<NSString *> *acts = [NSMutableArray array];
    if (self.hasPreview) [acts addObject:@"quicklook"];
    if ([SSUtil canOpenFilza]) [acts addObject:@"filza"];
    if (self.item.inLibrary || [self.item.path hasPrefix:@"/var/mobile/Media/DCIM"]) [acts addObject:@"photos"];
    [acts addObject:@"backup"];
    [acts addObject:@"copy"];
    BOOL blocked = self.item.inLibrary || [SSUtil isPathInAppBundle:self.item.path];
    if (!blocked) [acts addObject:@"trash"];
    self.actions = acts;
}

- (NSString *)titleForAction:(NSString *)action {
    if ([action isEqualToString:@"quicklook"]) return @"Xem toàn màn hình";
    if ([action isEqualToString:@"filza"]) return @"Mở thư mục chứa bằng Filza";
    if ([action isEqualToString:@"photos"]) return @"Mở app Ảnh";
    if ([action isEqualToString:@"backup"]) return @"Backup file này (file zip)";
    if ([action isEqualToString:@"copy"]) return @"Sao chép đường dẫn";
    if ([action isEqualToString:@"trash"]) {
        return self.item.isProtected ? @"Xoá vào thùng rác (vùng bảo vệ — cân nhắc kỹ)" : @"Chuyển vào thùng rác tạm";
    }
    return action;
}

#pragma mark - Tai du lieu phu

- (void)loadPreview {
    [SSThumb loadPreviewForItem:self.item completion:^(UIImage *image) {
        if (!image) return;
        self.previewImage = image;
        [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:0 inSection:0]]
                              withRowAnimation:UITableViewRowAnimationNone];
    }];
}

- (void)loadAlbumsIfPhoto {
    if (!self.item.inLibrary && ![self.item.path hasPrefix:@"/var/mobile/Media/DCIM"]) return;
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite handler:^(PHAuthorizationStatus status) {
        NSArray<NSString *> *names = @[];
        if (status == PHAuthorizationStatusAuthorized || status == PHAuthorizationStatusLimited) {
            @try {
                PHFetchOptions *opts = [[PHFetchOptions alloc] init];
                opts.predicate = [NSPredicate predicateWithFormat:@"filename == %@", self.item.name];
                PHAsset *asset = [PHAsset fetchAssetsWithOptions:opts].firstObject;
                if (asset) {
                    NSMutableArray<NSString *> *found = [NSMutableArray array];
                    for (NSNumber *type in @[@(PHAssetCollectionTypeAlbum), @(PHAssetCollectionTypeSmartAlbum)]) {
                        PHFetchResult<PHAssetCollection *> *cols =
                            [PHAssetCollection fetchAssetCollectionsContainingAsset:asset
                                                                             withType:(PHAssetCollectionType)[type integerValue]
                                                                              options:nil];
                        for (PHAssetCollection *c in cols) {
                            if (c.localizedTitle.length > 0 && ![found containsObject:c.localizedTitle]) {
                                [found addObject:c.localizedTitle];
                            }
                        }
                    }
                    names = found;
                }
            } @catch (NSException *e) {
                names = @[];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.albums = names;
            self.albumsLoaded = YES;
            [self rebuildInfoRows];
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:[self infoSection]]
                            withRowAnimation:UITableViewRowAnimationNone];
        });
    }];
}

- (void)loadVideoInfoIfVideo {
    if (self.item.kind != SSItemKindVideo) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:self.item.path] options:nil];
        NSString *line = nil;
        NSTimeInterval dur = CMTimeGetSeconds(asset.duration);
        if (dur > 0 && isfinite(dur)) {
            NSInteger t = (NSInteger)dur;
            line = [NSString stringWithFormat:@"%ld:%02ld", (long)(t / 60), (long)(t % 60)];
            AVAssetTrack *track = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
            if (track && track.naturalSize.width > 0) {
                line = [line stringByAppendingFormat:@" • %ld×%ld",
                        (long)track.naturalSize.width, (long)track.naturalSize.height];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.videoDetail = line ?: @"Không đọc được";
            [self rebuildInfoRows];
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:[self infoSection]]
                            withRowAnimation:UITableViewRowAnimationNone];
        });
    });
}

#pragma mark - Bang

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.hasPreview ? 3 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.hasPreview && section == 0) return 1;
    if (section == [self infoSection]) return (NSInteger)self.infoRows.count;
    return (NSInteger)self.actions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.hasPreview && section == 0) return @"Xem trước — chạm để xem toàn màn hình";
    if (section == [self infoSection]) return @"Thông tin & vị trí";
    return @"Thao tác";
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.hasPreview && indexPath.section == 0) return 240;
    return UITableViewAutomaticDimension;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.hasPreview && indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"previewcell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"previewcell"];
            UIImageView *iv = [[UIImageView alloc] initWithFrame:cell.contentView.bounds];
            iv.tag = 771;
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            iv.backgroundColor = [UIColor systemGray5Color];
            iv.userInteractionEnabled = YES;
            [iv addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openQuickLook)]];
            [cell.contentView addSubview:iv];
        }
        UIImageView *iv = (UIImageView *)[cell.contentView viewWithTag:771];
        iv.image = self.previewImage;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == [self infoSection]) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"infocell"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"infocell"];
        NSDictionary *row = self.infoRows[indexPath.row];
        cell.textLabel.text = row[@"value"];
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.text = row[@"label"];
        cell.detailTextLabel.numberOfLines = 1;
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.selectionStyle = indexPath.row == self.pathRowIndex ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"actioncell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"actioncell"];
    NSString *action = self.actions[indexPath.row];
    cell.textLabel.text = [self titleForAction:action];
    cell.textLabel.textColor = [action isEqualToString:@"trash"] ? [UIColor systemRedColor] : [UIColor labelColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.hasPreview && indexPath.section == 0) {
        UIView *iv = [cell.contentView viewWithTag:771];
        iv.frame = cell.contentView.bounds;
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == [self infoSection]) {
        if (indexPath.row == self.pathRowIndex) [self copyPath];
        return;
    }
    if (indexPath.section != [self actionsSection]) return;
    NSString *action = self.actions[indexPath.row];
    if ([action isEqualToString:@"quicklook"]) [self openQuickLook];
    else if ([action isEqualToString:@"filza"]) [self openInFilza];
    else if ([action isEqualToString:@"photos"]) [self openPhotosApp];
    else if ([action isEqualToString:@"backup"]) [self backupItem];
    else if ([action isEqualToString:@"copy"]) [self copyPath];
    else if ([action isEqualToString:@"trash"]) [self trashItemTapped];
}

#pragma mark - Thao tac

- (void)openQuickLook {
    if (![[NSFileManager defaultManager] fileExistsAtPath:self.item.path]) {
        [self showMessage:@"File không còn ở vị trí cũ" message:self.item.path];
        return;
    }
    QLPreviewController *ql = [[QLPreviewController alloc] init];
    ql.dataSource = self;
    [self presentViewController:ql animated:YES completion:nil];
}

- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)controller {
    return 1;
}

- (id<QLPreviewItem>)previewController:(QLPreviewController *)controller previewItemAtIndex:(NSInteger)index {
    return [NSURL fileURLWithPath:self.item.path];
}

- (void)openInFilza {
    NSString *folder = [self.item.path stringByDeletingLastPathComponent];
    NSURL *url = [SSUtil filzaURLForFolder:folder];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL success) {
        if (!success) {
            [self showMessage:@"Không mở được Filza"
                        message:@"Có thể máy chưa cài Filza, hoặc Filza không nhận đường dẫn này. Anh dùng nút Sao chép đường dẫn rồi dán vào Filza cũng được."];
        }
    }];
}

- (void)openPhotosApp {
    NSURL *url = [NSURL URLWithString:@"photos-redirect://"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)copyPath {
    [UIPasteboard generalPasteboard].string = self.item.path;
    [self showMessage:@"Đã sao chép đường dẫn" message:self.item.path];
}

- (void)backupItem {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *zipPath = nil;
        NSString *err = [SSUtil createBackupZipForItems:@[self.item] outPath:&zipPath];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) {
                [self showMessage:@"Backup không thành công" message:err];
                return;
            }
            [self shareZipAtPath:zipPath];
        });
    });
}

- (void)shareZipAtPath:(NSString *)zipPath {
    NSURL *url = [NSURL fileURLWithPath:zipPath];
    UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    av.popoverPresentationController.sourceView = self.view;
    av.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:av animated:YES completion:nil];
}

- (void)trashItemTapped {
    if (self.item.isProtected) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"⚠️ File thuộc vùng được bảo vệ"
            message:[NSString stringWithFormat:@"%@\n%@\nChỉ xoá khi anh thật chắc chắn — file sẽ vào thùng rác tạm, khôi phục được trong %ld ngày.",
                     self.item.note, self.item.path, (long)[SSUtil trashKeepDays]]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Vẫn xoá file này" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [self doTrashWithOverride:YES];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Chuyển vào thùng rác tạm?"
        message:[NSString stringWithFormat:@"%@ (%@) sẽ vào thùng rác tạm của SpaceScope, giữ %ld ngày rồi tự xoá hẳn. Khôi phục được trong tab Dọn dẹp.",
                 self.item.name, [SSUtil formatBytes:self.item.size], (long)[SSUtil trashKeepDays]]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Chuyển" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [self doTrashWithOverride:NO];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)doTrashWithOverride:(BOOL)override {
    NSString *err = override ? [SSUtil moveToTrashProtectedOverride:self.item.path]
                             : [SSUtil moveToTrash:self.item.path];
    if (err) {
        [self showMessage:@"Không xoá được" message:err];
        return;
    }
    SSLog(@"Chi tiet file: chuyen vao thung rac %@", self.item.path);
    if (self.onDeleted) self.onDeleted(self.item);
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)showMessage:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
