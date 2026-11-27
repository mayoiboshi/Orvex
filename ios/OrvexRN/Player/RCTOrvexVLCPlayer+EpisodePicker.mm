#import "RCTOrvexVLCPlayer+Private.h"
#import "../OrvexMountedGlassView.h"
#import "../OrvexGlassTrace.h"
#import "../OrvexGesturePolicy.h"
#import <React/UIView+React.h>
#import <react/renderer/components/OrvexNativeSpec/EventEmitters.h>
#import <react/renderer/components/OrvexNativeSpec/Props.h>
#include <algorithm>
#include <cmath>

using namespace facebook::react;

@implementation RCTOrvexVLCPlayer (EpisodePicker)

- (void)updateEpisodeQueueFromJSON:(NSString *)json
{
  [self closeEpisodePickerOverlay];
  _episodeQueueSessionId = nil;
  _episodeQueueItems = @[];
  _episodeQueueCurrentIndex = -1;
  if (json.length == 0 || json.length > 2 * 1024 * 1024) {
    [self updateEpisodePickerButton];
    return;
  }
  NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
  id decoded = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
  if (![decoded isKindOfClass:NSDictionary.class]) {
    [self updateEpisodePickerButton];
    return;
  }
  NSDictionary *payload = (NSDictionary *)decoded;
  NSString *sessionId = [payload[@"sessionId"] isKindOfClass:NSString.class] ? payload[@"sessionId"] : @"";
  NSArray *items = [payload[@"items"] isKindOfClass:NSArray.class] ? payload[@"items"] : @[];
  NSNumber *currentIndex = [payload[@"currentIndex"] isKindOfClass:NSNumber.class] ? payload[@"currentIndex"] : nil;
  if (sessionId.length == 0 || items.count < 1 || items.count > 5000 || currentIndex == nil) {
    [self updateEpisodePickerButton];
    return;
  }
  NSMutableArray<NSDictionary<NSString *, id> *> *validatedItems = [NSMutableArray arrayWithCapacity:items.count];
  NSMutableSet<NSString *> *mediaIds = [NSMutableSet new];
  BOOL valid = YES;
  for (NSUInteger position = 0; position < items.count; position += 1) {
    id candidate = items[position];
    if (![candidate isKindOfClass:NSDictionary.class]) { valid = NO; break; }
    NSDictionary *item = (NSDictionary *)candidate;
    NSNumber *index = [item[@"index"] isKindOfClass:NSNumber.class] ? item[@"index"] : nil;
    NSString *mediaId = [item[@"mediaId"] isKindOfClass:NSString.class] ? item[@"mediaId"] : @"";
    NSString *relativePath = [item[@"relativePath"] isKindOfClass:NSString.class] ? item[@"relativePath"] : @"";
    NSString *title = [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : @"";
    if (index == nil || index.unsignedIntegerValue != position ||
        mediaId.length == 0 || relativePath.length == 0 || title.length == 0 ||
        [mediaIds containsObject:mediaId]) { valid = NO; break; }
    [mediaIds addObject:mediaId];
    NSMutableDictionary *validated = [@{@"index": index, @"mediaId": mediaId,
                                       @"relativePath": relativePath, @"title": title} mutableCopy];
    if ([item[@"folderGrant"] isKindOfClass:NSString.class] &&
        [item[@"folderPath"] isKindOfClass:NSString.class]) {
      validated[@"folderGrant"] = item[@"folderGrant"];
      validated[@"folderPath"] = item[@"folderPath"];
    }
    if ([item[@"episodeLabel"] isKindOfClass:NSString.class]) validated[@"episodeLabel"] = item[@"episodeLabel"];
    if([item[@"fileGrant"] isKindOfClass:NSString.class]) validated[@"fileGrant"]=item[@"fileGrant"];
    if([item[@"fileIdentity"] isKindOfClass:NSString.class]) validated[@"fileIdentity"]=item[@"fileIdentity"];
    [validatedItems addObject:validated];
  }
  if (!valid || currentIndex.integerValue < 0 || currentIndex.unsignedIntegerValue >= validatedItems.count) {
    [self updateEpisodePickerButton];
    return;
  }
  _episodeQueueSessionId = [sessionId copy];
  _episodeQueueItems = [validatedItems copy];
  _episodeQueueCurrentIndex = currentIndex.integerValue;
  [self updateEpisodePickerButton];
}

- (void)updateEpisodePickerButton
{
  if (_episodesGlass == nil) return;
  BOOL available = _isFullscreen && !_controlsLocked && _player.media != nil && _episodeQueueItems.count >= 1 &&
      [_episodeQueueSessionId isEqualToString:_sessionId];
  if (!available && _episodePickerOverlay != nil) [self closeEpisodePickerOverlay];
  _episodesGlass.hidden = !available;
  _episodesButton.enabled = available;
}

- (void)showEpisodePicker
{
  [self resetTapTransportFeedback];
  if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
    [self cancelActiveGestureRestoringRate:YES];
    [self hideVolumeFeedback];
  }
  [self closeControlPopover];
  if (!_isFullscreen || !_fullscreenPresented || _episodeQueueItems.count < 1 ||
      ![_episodeQueueSessionId isEqualToString:_sessionId] || _episodePickerOverlay != nil) return;
  UIView *host = _fullscreenController.view;
  if (host == nil) return;

  [_fullscreenHideTimer invalidate];
  _fullscreenHideTimer = nil;
  _episodePickerRevision += 1;
  [_episodeThumbnailRequests removeAllObjects];
  _episodePickerSessionId = [_sessionId copy];
  _episodePickerViewGeneration = _viewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  _fullscreenController.episodePickerEscapeHandler = ^{
    [weakSelf closeEpisodePickerOverlay];
    [weakSelf closeControlPopover];
  };

  UIView *overlay = [[UIView alloc] initWithFrame:host.bounds];
  overlay.translatesAutoresizingMaskIntoConstraints = NO;
  overlay.backgroundColor = UIColor.clearColor;
  overlay.accessibilityViewIsModal = YES;

  UIButton *backdrop = [UIButton buttonWithType:UIButtonTypeCustom];
  backdrop.translatesAutoresizingMaskIntoConstraints = NO;
  backdrop.isAccessibilityElement = NO;
  backdrop.accessibilityElementsHidden = YES;
  [backdrop addTarget:self action:@selector(closeEpisodePickerOverlay) forControlEvents:UIControlEventTouchUpInside];
  [overlay addSubview:backdrop];

  UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
  layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
  layout.itemSize = CGSizeMake(168, 152);
  layout.minimumLineSpacing = 12;
  layout.sectionInset = UIEdgeInsetsMake(4, 12, 4, 12);
  UICollectionView *collection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
  collection.translatesAutoresizingMaskIntoConstraints = NO;
  collection.backgroundColor = UIColor.clearColor;
  collection.showsHorizontalScrollIndicator = NO;
  collection.alwaysBounceHorizontal = YES;
  collection.decelerationRate = UIScrollViewDecelerationRateFast;
  collection.dataSource = self;
  collection.delegate = self;
  [collection registerClass:OrvexEpisodePickerCell.class forCellWithReuseIdentifier:@"episode-picker-cell"];
  UIView *bottomShade = [[OrvexEpisodeBackdrop alloc] initWithFrame:CGRectZero];
  bottomShade.translatesAutoresizingMaskIntoConstraints = NO;
  bottomShade.userInteractionEnabled = NO;
  [overlay addSubview:bottomShade];
  [NSLayoutConstraint activateConstraints:@[
    [bottomShade.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
    [bottomShade.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
    [bottomShade.bottomAnchor constraintEqualToAnchor:overlay.bottomAnchor],
    [bottomShade.heightAnchor constraintEqualToConstant:178],
  ]];
  [overlay addSubview:collection];

  UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
  closeButton.translatesAutoresizingMaskIntoConstraints = NO;
  [closeButton setTitle:@"×" forState:UIControlStateNormal];
  closeButton.titleLabel.font = [UIFont systemFontOfSize:30 weight:UIFontWeightRegular];
  closeButton.tintColor = UIColor.whiteColor;
  closeButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
  closeButton.layer.cornerRadius = 22;
  closeButton.clipsToBounds = YES;
  closeButton.accessibilityLabel = @"关闭选集";
  [closeButton addTarget:self action:@selector(closeEpisodePickerOverlay) forControlEvents:UIControlEventTouchUpInside];
  [overlay addSubview:closeButton];

  [host addSubview:overlay];
  _episodePickerOverlay = overlay;
  _episodePickerCollectionView = collection;
  _episodePickerCloseButton = closeButton;
  [self layoutOverlayControls];
  [NSLayoutConstraint activateConstraints:@[
    [overlay.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
    [overlay.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
    [overlay.topAnchor constraintEqualToAnchor:host.topAnchor],
    [overlay.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    [backdrop.leadingAnchor constraintEqualToAnchor:overlay.leadingAnchor],
    [backdrop.trailingAnchor constraintEqualToAnchor:overlay.trailingAnchor],
    [backdrop.topAnchor constraintEqualToAnchor:overlay.topAnchor],
    [backdrop.bottomAnchor constraintEqualToAnchor:overlay.bottomAnchor],
    [collection.leadingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.leadingAnchor],
    [collection.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor],
    [collection.bottomAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.bottomAnchor constant:-8],
    [collection.heightAnchor constraintEqualToConstant:160],
    [closeButton.topAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.topAnchor constant:12],
    [closeButton.trailingAnchor constraintEqualToAnchor:overlay.safeAreaLayoutGuide.trailingAnchor constant:-16],
    [closeButton.widthAnchor constraintEqualToConstant:44],
    [closeButton.heightAnchor constraintEqualToConstant:44],
  ]];
  [_fullscreenController.view bringSubviewToFront:overlay];
  [_fullscreenController becomeFirstResponder];
  [collection reloadData];
  [host layoutIfNeeded];
  if (_episodeQueueCurrentIndex >= 0 && _episodeQueueCurrentIndex < (NSInteger)_episodeQueueItems.count) {
    [collection scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:_episodeQueueCurrentIndex inSection:0]
                        atScrollPosition:UICollectionViewScrollPositionLeft
                                animated:NO];
  }
  UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, closeButton);
}

- (void)closeEpisodePickerOverlay
{
  if (_episodePickerOverlay == nil) return;
  _episodePickerRevision += 1;
  [_episodeThumbnailRequests removeAllObjects];
  [_episodePickerCollectionView setDataSource:nil];
  [_episodePickerCollectionView setDelegate:nil];
  [_episodePickerOverlay removeFromSuperview];
  _episodePickerOverlay = nil;
  _episodePickerCollectionView = nil;
  _episodePickerCloseButton = nil;
  _episodePickerSessionId = nil;
  _episodePickerViewGeneration = 0;
  [self layoutOverlayControls];
  if (_isFullscreen && !_isExitingFullscreen) [self showFullscreenControlsAndScheduleHide];
  if (_fullscreenController != nil) [_fullscreenController becomeFirstResponder];
}

- (void)episodePickerItemSelectedAtIndex:(NSInteger)index
{
  if (!_isFullscreen || _episodePickerOverlay == nil ||
      _episodePickerViewGeneration != _viewGeneration ||
      ![_episodePickerSessionId isEqualToString:_sessionId] ||
      ![_episodeQueueSessionId isEqualToString:_sessionId] ||
      index < 0 || index >= (NSInteger)_episodeQueueItems.count) return;
  if (index == _episodeQueueCurrentIndex) {
    [self closeEpisodePickerOverlay];
    return;
  }
  NSString *capturedSessionId = [_sessionId copy];
  NSUInteger capturedGeneration = _viewGeneration;
  [self closeEpisodePickerOverlay];
  if (capturedGeneration != _viewGeneration || ![capturedSessionId isEqualToString:_sessionId]) return;
  _activeControlType = @"episodeSelection";
  [self emitControlEvent:@"episodeSelected"
               requestId:@""
                   value:[NSString stringWithFormat:@"%ld", (long)index]
                   error:nil];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section
{
  return collectionView == _episodePickerCollectionView ? (NSInteger)_episodeQueueItems.count : 0;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView
                            cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
  OrvexEpisodePickerCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"episode-picker-cell"
                                                                            forIndexPath:indexPath];
  if (indexPath.item < 0 || indexPath.item >= (NSInteger)_episodeQueueItems.count) return cell;
  NSDictionary<NSString *, id> *item = _episodeQueueItems[(NSUInteger)indexPath.item];
  NSString *mediaId = [item[@"mediaId"] isKindOfClass:NSString.class] ? item[@"mediaId"] : @"";
  NSString *relativePath = [item[@"relativePath"] isKindOfClass:NSString.class] ? item[@"relativePath"] : @"";
  NSString *folderGrant = [item[@"folderGrant"] isKindOfClass:NSString.class] ? item[@"folderGrant"] : @"";
  NSString *folderPath = [item[@"folderPath"] isKindOfClass:NSString.class] ? item[@"folderPath"] : @"";
  NSString *title = [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : @"";
  cell.representedMediaId = mediaId;
  [cell configureWithTitle:title episodeLabel:[item[@"episodeLabel"] isKindOfClass:NSString.class] ? item[@"episodeLabel"] : @"" selected:indexPath.item == _episodeQueueCurrentIndex accent:[UIColor colorWithRed:0.43 green:0.9 blue:0.35 alpha:1]];
  if (mediaId.length == 0 || relativePath.length == 0 || cell.thumbnailView.image != nil) return cell;
  NSUInteger capturedRevision = _episodePickerRevision;
  NSString *requestKey = [NSString stringWithFormat:@"%lu:%@:%ld:%@", (unsigned long)capturedRevision,
      _episodePickerSessionId, (long)_episodePickerViewGeneration, mediaId];
  if ([_episodeThumbnailRequests containsObject:requestKey]) return cell;
  [_episodeThumbnailRequests addObject:requestKey];
  NSString *capturedSessionId = [_episodePickerSessionId copy];
  NSUInteger capturedGeneration = _episodePickerViewGeneration;
  __weak RCTOrvexVLCPlayer *weakSelf = self;
  __weak OrvexEpisodePickerCell *weakCell = cell;
  [[OrvexThumbnailCache sharedCache] requestMediaId:mediaId relativePath:relativePath
                                        folderGrant:folderGrant folderPath:folderPath
                                          fileGrant:[item[@"fileGrant"] isKindOfClass:NSString.class] ? item[@"fileGrant"] : @""
                                       fileIdentity:[item[@"fileIdentity"] isKindOfClass:NSString.class] ? item[@"fileIdentity"] : @""
                                         completion:^(UIImage *image) {
    RCTOrvexVLCPlayer *strongSelf = weakSelf;
    OrvexEpisodePickerCell *strongCell = weakCell;
    if (strongSelf == nil) return;
    [strongSelf->_episodeThumbnailRequests removeObject:requestKey];
    if (strongCell == nil || image == nil || strongSelf->_episodePickerOverlay == nil ||
        strongSelf->_episodePickerRevision != capturedRevision ||
        strongSelf->_viewGeneration != capturedGeneration ||
        ![strongSelf->_sessionId isEqualToString:capturedSessionId] ||
        ![strongCell.representedMediaId isEqualToString:mediaId]) return;
    strongCell.thumbnailView.image = image;
  }];
  return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
  if (collectionView == _episodePickerCollectionView) {
    [self episodePickerItemSelectedAtIndex:indexPath.item];
  }
}

@end
