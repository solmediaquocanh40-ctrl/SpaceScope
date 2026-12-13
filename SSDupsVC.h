#import <UIKit/UIKit.h>
#import "SSModels.h"

NS_ASSUME_NONNULL_BEGIN

@interface SSDupDetailVC : UITableViewController
@property (nonatomic, strong) SSDupGroup *group;
@property (nonatomic, strong, nullable) UIView *footerView;
@property (nonatomic, strong, nullable) UIButton *trashButton;
@property (nonatomic, strong, nullable) UIButton *backupButton;
@property (nonatomic, strong) NSMutableSet<NSString *> *selectedPaths;
- (instancetype)initWithGroup:(SSDupGroup *)group;
- (void)trashSelectedTapped;
- (void)backupSelectedTapped;
- (void)toggleAllTapped;
- (void)layoutFooterForWidth:(CGFloat)w;
- (void)backupItems:(NSArray<SSFileItem *> *)items;
- (void)shareZipAtPath:(NSString *)zipPath;
- (void)openDetailForItem:(SSFileItem *)item;
- (void)handleDeletedItem:(SSFileItem *)item;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gr;
@end

@interface SSDupsVC : UITableViewController
@property (nonatomic, strong) NSMutableSet<SSDupGroup *> *selectedGroups;
@property (nonatomic, assign) BOOL selecting;
- (void)storeUpdated:(NSNotification *)note;
- (void)toggleSelectMode;
- (void)selectAllGroupsTapped;
- (void)updateDupToolbar;
- (NSArray<SSFileItem *> *)selectedCopies;
- (void)backupSelectedGroupsTapped;
- (void)deleteSelectedGroupsTapped;
- (void)trashCopies:(NSArray<SSFileItem *> *)targets;
- (void)backupItems:(NSArray<SSFileItem *> *)items;
- (void)shareZipAtPath:(NSString *)zipPath;
- (void)showMessage:(NSString *)title message:(NSString *)message;
@end

NS_ASSUME_NONNULL_END
