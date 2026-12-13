#import "SSDupsVC.h"
#import "SSUtil.h"
#import "SSLog.h"
#import "SSFileDetailVC.h"
#import "SSThumb.h"

@implementation SSDupsVC

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [SSUtil applyThemeToViewController:self];
    self.title = @"Trùng lặp";
    self.selectedGroups = [NSMutableSet set];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Chọn"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self action:@selector(toggleSelectMode)];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeUpdated:) name:SSStoreDidUpdateNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
    if (self.selecting) {
        [self updateDupToolbar];
        self.navigationController.toolbarHidden = NO;
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    self.navigationController.toolbarHidden = YES;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)storeUpdated:(NSNotification *)note {
    if ([SSStore sharedStore].scanning) {
        [self.selectedGroups removeAllObjects];
        if (self.selecting) [self toggleSelectMode];
    }
    [self.tableView reloadData];
    if (self.selecting) [self updateDupToolbar];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    SSScanResult *r = [SSStore sharedStore].result;
    return MAX((NSInteger)(r ? r.dupGroups.count : 0), 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    SSScanResult *r = [SSStore sharedStore].result;
    if (!r) return @"Chưa có dữ liệu — sang tab Tổng quan và quét trước";
    return [NSString stringWithFormat:@"%lu nhóm trùng 100%% nội dung — xoá bản sao được %@, file gốc luôn giữ lại",
            (unsigned long)r.dupGroups.count, [SSUtil formatBytes:[r dupWastedBytes]]];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    SSScanResult *r = [SSStore sharedStore].result;
    if (!r || r.dupGroups.count == 0) {
        cell.textLabel.text = @"Chưa phát hiện nhóm trùng nào";
        cell.detailTextLabel.text = @"Chỉ tính file từ ngưỡng đã đặt trong Cài đặt, đối chiếu bằng hash nội dung.";
        cell.detailTextLabel.numberOfLines = 2;
        cell.accessoryType = UITableViewCellAccessoryNone;
        [SSThumb clearThumbnailForCell:cell];
        return cell;
    }
    SSDupGroup *g = r.dupGroups[indexPath.row];
    cell.textLabel.text = g.original ? g.original.name : (g.items.firstObject.name ?: @"");
    cell.textLabel.numberOfLines = 2;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu bản giống hệt • mỗi bản %@ • xoá bản sao được %@",
                                 (unsigned long)g.items.count, [SSUtil formatBytes:g.fileSize], [SSUtil formatBytes:[g wastedBytes]]];
    cell.detailTextLabel.numberOfLines = 2;
    SSFileItem *rep = g.original ?: g.items.firstObject;
    if (rep) [SSThumb applyThumbnailToCell:cell item:rep];
    else [SSThumb clearThumbnailForCell:cell];
    if (self.selecting) {
        if ([g deletableCopies].count == 0) {
            cell.accessoryType = UITableViewCellAccessoryNone;
            cell.textLabel.textColor = [UIColor secondaryLabelColor];
        } else {
            cell.accessoryType = [self.selectedGroups containsObject:g] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            cell.textLabel.textColor = [UIColor labelColor];
        }
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.textColor = [UIColor labelColor];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SSScanResult *r = [SSStore sharedStore].result;
    if (!r || r.dupGroups.count == 0) return;
    SSDupGroup *g = r.dupGroups[indexPath.row];
    if (self.selecting) {
        if ([g deletableCopies].count == 0) {
            [self showMessage:@"Nhóm này chỉ xem" message:@"Mọi bản sao của nhóm này đều nằm trong thư viện Ảnh hoặc vùng được bảo vệ — không xoá hàng loạt được. Bấm vào nhóm (khi không ở chế độ Chọn) để xem chi tiết từng bản."];
            return;
        }
        if ([self.selectedGroups containsObject:g]) [self.selectedGroups removeObject:g];
        else [self.selectedGroups addObject:g];
        [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        [self updateDupToolbar];
        return;
    }
    SSDupDetailVC *detail = [[SSDupDetailVC alloc] initWithGroup:g];
    [self.navigationController pushViewController:detail animated:YES];
}

#pragma mark - Che do chon nhom (xoa ban sao hang loat)

- (void)toggleSelectMode {
    self.selecting = !self.selecting;
    if (!self.selecting) [self.selectedGroups removeAllObjects];
    self.navigationItem.rightBarButtonItem.title = self.selecting ? @"Xong" : @"Chọn";
    if (self.selecting) {
        [self updateDupToolbar];
        self.navigationController.toolbarHidden = NO;
    } else {
        self.navigationController.toolbarHidden = YES;
    }
    [self.tableView reloadData];
}

- (void)updateDupToolbar {
    NSArray<SSFileItem *> *copies = [self selectedCopies];
    int64_t total = 0;
    for (SSFileItem *it in copies) total += it.size;
    UIBarButtonItem *all = [[UIBarButtonItem alloc] initWithTitle:@"Chọn hết" style:UIBarButtonItemStylePlain target:self action:@selector(selectAllGroupsTapped)];
    UIBarButtonItem *flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    UIBarButtonItem *backup = [[UIBarButtonItem alloc] initWithTitle:[NSString stringWithFormat:@"Backup (%lu nhóm)", (unsigned long)self.selectedGroups.count]
                                                               style:UIBarButtonItemStylePlain target:self action:@selector(backupSelectedGroupsTapped)];
    UIBarButtonItem *del = [[UIBarButtonItem alloc] initWithTitle:[NSString stringWithFormat:@"Xoá bản sao (%lu • %@)", (unsigned long)copies.count, [SSUtil formatBytes:total]]
                                                            style:UIBarButtonItemStylePlain target:self action:@selector(deleteSelectedGroupsTapped)];
    backup.enabled = copies.count > 0;
    del.enabled = copies.count > 0;
    self.toolbarItems = @[all, flex, backup, flex, del];
}

- (void)selectAllGroupsTapped {
    SSScanResult *r = [SSStore sharedStore].result;
    NSMutableArray<SSDupGroup *> *selectable = [NSMutableArray array];
    for (SSDupGroup *g in r.dupGroups) {
        if ([g deletableCopies].count > 0) [selectable addObject:g];
    }
    BOOL allSelected = selectable.count > 0 && self.selectedGroups.count == (NSInteger)selectable.count;
    if (allSelected) [self.selectedGroups removeAllObjects];
    else [self.selectedGroups addObjectsFromArray:selectable];
    [self.tableView reloadData];
    [self updateDupToolbar];
}

- (NSArray<SSFileItem *> *)selectedCopies {
    NSMutableArray<SSFileItem *> *out = [NSMutableArray array];
    for (SSDupGroup *g in self.selectedGroups) [out addObjectsFromArray:[g deletableCopies]];
    return out;
}

- (void)backupSelectedGroupsTapped {
    NSArray<SSFileItem *> *copies = [self selectedCopies];
    if (copies.count == 0) {
        [self showMessage:@"Chưa chọn nhóm nào" message:@"Tick vào các nhóm muốn backup bản sao trước."];
        return;
    }
    [self backupItems:copies];
}

- (void)deleteSelectedGroupsTapped {
    NSArray<SSFileItem *> *targets = [self selectedCopies];
    if (targets.count == 0) {
        [self showMessage:@"Chưa chọn nhóm nào" message:@"Tick vào các nhóm muốn xoá bản sao, hoặc bấm \"Chọn hết\". File gốc của mỗi nhóm luôn được giữ lại."];
        return;
    }
    int64_t total = 0;
    NSInteger risky = 0;
    for (SSFileItem *it in targets) {
        total += it.size;
        if (it.level != SSFileLevelSafe) risky++;
    }
    if (risky == 0) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Chuyển bản sao vào thùng rác tạm?"
            message:[NSString stringWithFormat:@"%lu bản sao (%@) của %lu nhóm — tất cả đều ở mức an toàn. FILE GỐC của mỗi nhóm vẫn ở nguyên vị trí. Khôi phục được trong tab Dọn dẹp.",
                     (unsigned long)targets.count, [SSUtil formatBytes:total], (unsigned long)self.selectedGroups.count]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Chuyển tất cả" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [self trashCopies:targets];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Có bản sao cần cân nhắc"
        message:[NSString stringWithFormat:@"Trong %lu bản sao (%@) có %ld bản ở mức 🟡 Cân nhắc hoặc 🔴 Không nên xoá. Anh nên backup trước để đề phòng xoá nhầm. FILE GỐC luôn được giữ lại.",
                 (unsigned long)targets.count, [SSUtil formatBytes:total], (long)risky]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Backup rồi xoá" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *zipPath = nil;
            NSString *err = [SSUtil createBackupZipForItems:targets outPath:&zipPath];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (err) {
                    [self showMessage:@"Backup không thành công — chưa xoá gì cả" message:err];
                    return;
                }
                SSLog(@"Trung lap: da backup truoc khi xoa hang loat: %@", zipPath);
                [self trashCopies:targets];
            });
        });
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Xoá luôn (không backup)" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [self trashCopies:targets];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)trashCopies:(NSArray<SSFileItem *> *)targets {
    NSInteger ok = 0;
    int64_t freed = 0;
    NSString *firstError = nil;
    NSMutableSet<SSDupGroup *> *affected = [NSMutableSet set];
    for (SSFileItem *it in targets) {
        NSString *err = [SSUtil moveToTrash:it.path];
        if (err) { if (!firstError) firstError = err; continue; }
        ok++;
        freed += it.size;
        for (SSDupGroup *g in self.selectedGroups) {
            if ([g.items containsObject:it]) {
                [g.items removeObject:it];
                [affected addObject:g];
            }
        }
    }
    SSScanResult *r = [SSStore sharedStore].result;
    for (SSDupGroup *g in affected) {
        if (g.items.count <= 1) [r.dupGroups removeObject:g];
    }
    SSLog(@"Trung lap: chuyen %ld/%lu ban sao cua %lu nhom vao thung rac (%@)",
          (long)ok, (unsigned long)targets.count, (unsigned long)affected.count, [SSUtil formatBytes:freed]);
    if (self.selecting) [self toggleSelectMode];
    [self.tableView reloadData];
    NSString *msg = [NSString stringWithFormat:@"Đã chuyển %ld bản sao (%@) vào thùng rác tạm. File gốc của các nhóm vẫn ở nguyên vị trí.", (long)ok, [SSUtil formatBytes:freed]];
    if (firstError) msg = [msg stringByAppendingFormat:@"\nCó bản sao không chuyển được: %@", firstError];
    [self showMessage:@"Đã dọn" message:msg];
}

- (void)backupItems:(NSArray<SSFileItem *> *)items {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *zipPath = nil;
        NSString *err = [SSUtil createBackupZipForItems:items outPath:&zipPath];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) {
                UIAlertController *e = [UIAlertController alertControllerWithTitle:@"Backup không thành công" message:err preferredStyle:UIAlertControllerStyleAlert];
                [e addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:e animated:YES completion:nil];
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

- (void)showMessage:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end

@implementation SSDupDetailVC

- (instancetype)initWithGroup:(SSDupGroup *)group {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _group = group;
        _selectedPaths = [NSMutableSet set];
        for (SSFileItem *it in [group deletableCopies]) [_selectedPaths addObject:it.path];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [SSUtil applyThemeToViewController:self];
    self.title = @"Nhóm trùng";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Bỏ chọn hết"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self action:@selector(toggleAllTapped)];
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:@"Chuyển các bản sao đã chọn vào thùng rác" forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [btn addTarget:self action:@selector(trashSelectedTapped) forControlEvents:UIControlEventTouchUpInside];
    UIButton *bk = [UIButton buttonWithType:UIButtonTypeSystem];
    [bk setTitle:@"Backup các bản sao đã chọn (file zip)" forState:UIControlStateNormal];
    bk.titleLabel.font = [UIFont systemFontOfSize:15];
    [bk addTarget:self action:@selector(backupSelectedTapped) forControlEvents:UIControlEventTouchUpInside];
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 124)];
    [footer addSubview:btn];
    [footer addSubview:bk];
    self.trashButton = btn;
    self.backupButton = bk;
    self.footerView = footer;
    [self layoutFooterForWidth:footer.bounds.size.width];
    self.tableView.tableFooterView = footer;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    lp.minimumPressDuration = 0.5;
    [self.tableView addGestureRecognizer:lp];
}

// Dung lai khung footer theo chieu rong that khi layout (sua loi 1.0.0).
- (void)layoutFooterForWidth:(CGFloat)w {
    if (w <= 0) return;
    self.footerView.frame = CGRectMake(0, 0, w, 124);
    self.trashButton.frame = CGRectMake(16, 8, w - 32, 48);
    self.backupButton.frame = CGRectMake(16, 64, w - 32, 44);
}

- (void)toggleAllTapped {
    NSArray<SSFileItem *> *copies = [self.group deletableCopies];
    BOOL allSelected = copies.count > 0;
    for (SSFileItem *it in copies) {
        if (![self.selectedPaths containsObject:it.path]) { allSelected = NO; break; }
    }
    if (allSelected) {
        [self.selectedPaths removeAllObjects];
        self.navigationItem.rightBarButtonItem.title = @"Chọn hết";
    } else {
        for (SSFileItem *it in copies) [self.selectedPaths addObject:it.path];
        self.navigationItem.rightBarButtonItem.title = @"Bỏ chọn hết";
    }
    [self.tableView reloadData];
}

- (void)backupSelectedTapped {
    NSMutableArray<SSFileItem *> *targets = [NSMutableArray array];
    for (SSFileItem *it in [self.group deletableCopies]) {
        if ([self.selectedPaths containsObject:it.path]) [targets addObject:it];
    }
    if (targets.count == 0) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Chưa chọn bản sao nào" message:@"Chạm vào từng bản sao để chọn trước khi backup." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    [self backupItems:targets];
}

- (void)backupItems:(NSArray<SSFileItem *> *)items {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *zipPath = nil;
        NSString *err = [SSUtil createBackupZipForItems:items outPath:&zipPath];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) {
                UIAlertController *e = [UIAlertController alertControllerWithTitle:@"Backup không thành công" message:err preferredStyle:UIAlertControllerStyleAlert];
                [e addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:e animated:YES completion:nil];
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

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (w > 0 && fabs(self.footerView.frame.size.width - w) > 0.5) {
        [self layoutFooterForWidth:w];
        self.tableView.tableFooterView = self.footerView;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.group.items.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [NSString stringWithFormat:@"%lu bản giống hệt nhau 100%% — mỗi bản %@", (unsigned long)self.group.items.count, [SSUtil formatBytes:self.group.fileSize]];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    SSFileItem *it = self.group.items[indexPath.row];
    [SSThumb applyThumbnailToCell:cell item:it];
    cell.textLabel.text = it.name;
    cell.textLabel.numberOfLines = 2;
    if (it == self.group.original) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"🔒 FILE GỐC — GIỮ LẠI (không xoá được)\n%@", it.path];
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.textLabel.textColor = [UIColor systemGreenColor];
    } else if (it.inLibrary) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"Trong thư viện Ảnh — xoá bằng app Ảnh để không hỏng thư viện\n%@", it.path];
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.textLabel.textColor = [UIColor labelColor];
    } else if (it.isProtected) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"🛡️ Đang được bảo vệ — không chọn xoá hàng loạt ở đây\n%@", it.path];
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.textLabel.textColor = [UIColor labelColor];
    } else {
        NSMutableString *sub = [NSMutableString stringWithFormat:@"Bản sao — %@ • %@", it.appName.length > 0 ? it.appName : @"File rời", [it levelLabel]];
        if (it.note.length > 0) [sub appendFormat:@"\n%@", it.note];
        [sub appendFormat:@"\n%@", it.path];
        cell.detailTextLabel.text = sub;
        cell.accessoryType = [self.selectedPaths containsObject:it.path] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.textLabel.textColor = [UIColor labelColor];
    }
    cell.detailTextLabel.numberOfLines = 4;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SSFileItem *it = self.group.items[indexPath.row];
    if (it == self.group.original || it.inLibrary || it.isProtected) {
        [self openDetailForItem:it];
        return;
    }
    if ([self.selectedPaths containsObject:it.path]) [self.selectedPaths removeObject:it.path];
    else [self.selectedPaths addObject:it.path];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)trashSelectedTapped {
    NSMutableArray<SSFileItem *> *targets = [NSMutableArray array];
    for (SSFileItem *it in [self.group deletableCopies]) {
        if ([self.selectedPaths containsObject:it.path]) [targets addObject:it];
    }
    if (targets.count == 0) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Chưa chọn bản sao nào" message:@"Chạm vào từng bản sao để chọn/bỏ chọn. File gốc luôn bị khoá, không chọn được." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    int64_t total = 0;
    for (SSFileItem *it in targets) total += it.size;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Chuyển bản sao vào thùng rác?"
        message:[NSString stringWithFormat:@"%lu bản sao (%@) sẽ vào thùng rác tạm, giữ %ld ngày. FILE GỐC vẫn ở nguyên vị trí.", (unsigned long)targets.count, [SSUtil formatBytes:total], (long)[SSUtil trashKeepDays]]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Chuyển" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        NSInteger ok = 0;
        NSString *firstError = nil;
        for (SSFileItem *it in targets) {
            NSString *err = [SSUtil moveToTrash:it.path];
            if (err) { if (!firstError) firstError = err; }
            else { ok++; [self.group.items removeObject:it]; }
        }
        SSLog(@"Nhom trung: chuyen %ld/%lu ban sao vao thung rac", (long)ok, (unsigned long)targets.count);
        if (self.group.items.count <= 1) {
            [[[SSStore sharedStore].result dupGroups] removeObject:self.group];
            [self.navigationController popViewControllerAnimated:YES];
        } else {
            [self.tableView reloadData];
        }
        if (firstError) {
            UIAlertController *e = [UIAlertController alertControllerWithTitle:@"Có bản sao không chuyển được" message:firstError preferredStyle:UIAlertControllerStyleAlert];
            [e addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:e animated:YES completion:nil];
        }
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}


#pragma mark - Trang chi tiet file

- (void)handleLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    CGPoint p = [gr locationInView:self.tableView];
    NSIndexPath *ip = [self.tableView indexPathForRowAtPoint:p];
    if (!ip || ip.row >= (NSInteger)self.group.items.count) return;
    [self openDetailForItem:self.group.items[ip.row]];
}

- (void)openDetailForItem:(SSFileItem *)item {
    SSFileDetailVC *d = [[SSFileDetailVC alloc] initWithItem:item];
    __weak SSDupDetailVC *weakSelf = self;
    d.onDeleted = ^(SSFileItem *deleted) { [weakSelf handleDeletedItem:deleted]; };
    [self.navigationController pushViewController:d animated:YES];
}

- (void)handleDeletedItem:(SSFileItem *)item {
    [self.group.items removeObject:item];
    [self.selectedPaths removeObject:item.path];
    if (self.group.items.count <= 1) {
        [[[SSStore sharedStore].result dupGroups] removeObject:self.group];
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self.tableView reloadData];
    }
}

@end
