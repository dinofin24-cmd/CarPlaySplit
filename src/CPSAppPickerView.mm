#import "CPSAppPickerView.h"
#import "CPSPreferences.h"

@interface CPSAppItem : NSObject
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, strong) UIImage *iconImage;
@end

@implementation CPSAppItem
@end

@interface CPSAppPickerCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@end

@implementation CPSAppPickerCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
        self.contentView.layer.cornerRadius = 12.0;

        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.layer.cornerRadius = 12.0;
        _iconView.clipsToBounds = YES;
        [self.contentView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _nameLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
        _nameLabel.textColor = [UIColor whiteColor];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.numberOfLines = 1;
        [self.contentView addSubview:_nameLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat iconSize = MIN(w - 20.0, 48.0);
    self.iconView.frame = CGRectMake((w - iconSize) / 2.0, 8.0, iconSize, iconSize);
    self.nameLabel.frame = CGRectMake(4.0, CGRectGetMaxY(self.iconView.frame) + 4.0, w - 8.0, 16.0);
}

@end

@interface CPSAppPickerView () <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UIVisualEffectView *blurBg;
@property (nonatomic, strong) UISegmentedControl *targetControl;
@property (nonatomic, strong) UIButton *exitSplitButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) NSArray<CPSAppItem *> *apps;
@end

@implementation CPSAppPickerView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _selectedTarget = CPSPickerTargetHybridRight;
        _apps = @[];
        self.clipsToBounds = YES;
        self.layer.cornerRadius = 14.0;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;

        _blurBg = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        [self addSubview:_blurBg];

        _targetControl = [[UISegmentedControl alloc] initWithItems:@[@"Trái", @"Phải", @"Full", @"Hybrid Phải"]];
        _targetControl.selectedSegmentIndex = _selectedTarget;
        [_targetControl addTarget:self action:@selector(targetChanged:) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_targetControl];

        _exitSplitButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_exitSplitButton setTitle:@"Tắt Split" forState:UIControlStateNormal];
        _exitSplitButton.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
        _exitSplitButton.tintColor = [UIColor systemOrangeColor];
        [_exitSplitButton addTarget:self action:@selector(handleExitSplit) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_exitSplitButton];

        _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_closeButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
        _closeButton.tintColor = [UIColor whiteColor];
        [_closeButton addTarget:self action:@selector(handleClose) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_closeButton];

        UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
        layout.itemSize = CGSizeMake(78.0, 82.0);
        layout.minimumInteritemSpacing = 10.0;
        layout.minimumLineSpacing = 10.0;
        layout.sectionInset = UIEdgeInsetsMake(10.0, 12.0, 12.0, 12.0);

        _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
        _collectionView.backgroundColor = [UIColor clearColor];
        _collectionView.dataSource = self;
        _collectionView.delegate = self;
        [_collectionView registerClass:[CPSAppPickerCell class] forCellWithReuseIdentifier:@"AppCell"];
        [self addSubview:_collectionView];
    }
    return self;
}

- (void)setSelectedTarget:(CPSPickerTarget)selectedTarget {
    _selectedTarget = selectedTarget;
    self.targetControl.selectedSegmentIndex = selectedTarget;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    self.blurBg.frame = self.bounds;

    CGFloat topY = 10.0;
    CGFloat barH = 30.0;
    self.closeButton.frame = CGRectMake(w - 38.0, topY, 30.0, barH);
    self.exitSplitButton.frame = CGRectMake(w - 112.0, topY, 70.0, barH);
    self.targetControl.frame = CGRectMake(12.0, topY, MAX(120.0, w - 130.0), barH);

    CGFloat listY = topY + barH + 8.0;
    self.collectionView.frame = CGRectMake(0, listY, w, MAX(0, h - listY));
}

- (void)reloadInstalledApps {
    NSMutableArray<CPSAppItem *> *list = [NSMutableArray array];
    NSArray<NSString *> *excluded = [CPSPreferences sharedInstance].excludedBundleIDs ?: @[];

    Class appCtrlCls = NSClassFromString(@"SBApplicationController");
    id appCtrl = CPSSafeInvoke(appCtrlCls, @"sharedInstance");
    NSArray *allApps = CPSSafeInvoke(appCtrl, @"allInstalledApplications");
    if (!allApps) {
        allApps = CPSSafeInvoke(appCtrl, @"allApplications");
    }

    SEL iconSel = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
    BOOL hasIconMethod = [[UIImage class] respondsToSelector:iconSel];
    CGFloat scale = [UIScreen mainScreen].scale;

    for (id app in allApps) {
        NSString *bundleID = CPSSafeInvoke(app, @"bundleIdentifier");
        if (!bundleID.length) continue;
        if ([excluded containsObject:bundleID]) continue;

        // Filter internal Apple daemons while keeping user apps & useful Apple apps (Maps/Safari/Music)
        id appInfo = CPSSafeInvoke(app, @"info");
        NSString *bundleType = CPSSafeInvoke(appInfo, @"bundleType") ?: CPSSafeInvoke(app, @"bundleType");
        BOOL isUserApp = [bundleType isEqualToString:@"User"];
        BOOL isAllowedAppleApp = ([bundleID isEqualToString:@"com.apple.mobilesafari"] ||
                                  [bundleID isEqualToString:@"com.apple.Maps"] ||
                                  [bundleID isEqualToString:@"com.apple.Music"] ||
                                  [bundleID isEqualToString:@"com.apple.MobileSMS"]);
        if (!isUserApp && !isAllowedAppleApp) {
            continue;
        }

        NSString *displayName = CPSSafeInvoke(app, @"displayName");
        if (!displayName.length) {
            displayName = CPSSafeInvoke(appInfo, @"displayName") ?: bundleID;
        }

        CPSAppItem *item = [[CPSAppItem alloc] init];
        item.bundleID = bundleID;
        item.displayName = displayName;
        if (hasIconMethod) {
            item.iconImage = ((UIImage *(*)(id, SEL, NSString *, int, CGFloat))objc_msgSend)(
                [UIImage class], iconSel, bundleID, 0, scale
            );
        }
        [list addObject:item];
    }

    [list sortUsingComparator:^NSComparisonResult(CPSAppItem *a, CPSAppItem *b) {
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];

    self.apps = list;
    [self.collectionView reloadData];
    CPSLog("AppPicker loaded %lu eligible apps", (unsigned long)list.count);
}

#pragma mark - Actions

- (void)targetChanged:(UISegmentedControl *)sender {
    _selectedTarget = (CPSPickerTarget)sender.selectedSegmentIndex;
}

- (void)handleExitSplit {
    if ([self.delegate respondsToSelector:@selector(appPickerDidRequestExitSplit:)]) {
        [self.delegate appPickerDidRequestExitSplit:self];
    }
}

- (void)handleClose {
    if ([self.delegate respondsToSelector:@selector(appPickerDidRequestClose:)]) {
        [self.delegate appPickerDidRequestClose:self];
    }
}

#pragma mark - UICollectionView

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)self.apps.count;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    CPSAppPickerCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"AppCell" forIndexPath:indexPath];
    CPSAppItem *item = self.apps[(NSUInteger)indexPath.item];
    cell.nameLabel.text = item.displayName;
    cell.iconView.image = item.iconImage ?: [UIImage systemImageNamed:@"app.fill"];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    CPSAppItem *item = self.apps[(NSUInteger)indexPath.item];
    if ([self.delegate respondsToSelector:@selector(appPicker:didSelectBundleID:displayName:target:)]) {
        [self.delegate appPicker:self
               didSelectBundleID:item.bundleID
                     displayName:item.displayName
                          target:self.selectedTarget];
    }
}

@end
