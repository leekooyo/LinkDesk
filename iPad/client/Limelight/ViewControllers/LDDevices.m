// LinkDesk iPad additions. GPL-3.0-or-later; see LICENSE.txt.
#import "LDControls.h"
#import "LDQrScanViewController.h"
#import "../Network/LDEndpoint.h"
#import "MainFrameViewController.h"
#import "StreamFrameViewController.h"
#import "CryptoManager.h"
#import "MDNSManager.h"
#import "AppListResponse.h"
#import "ServerInfoResponse.h"
#import "DataManager.h"
#import "TemporaryApp.h"

#if TARGET_OS_SIMULATOR && DEBUG
#include "../../tests/LDSessionSmoke.inc"
#endif

typedef void (^LDWork)(void);

static NSString * const LDLan = @"局域网";
static NSString * const LDTail = @"Tailscale";
static NSString * const LDBonjour = @"bonjour";

static NSString *LDNormalize(NSString *input, BOOL *tail) {
    NSString *value = [input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    const char *ascii = [value cStringUsingEncoding:NSASCIIStringEncoding];
    LDEndpoint endpoint;
    if (!ascii || strlen(ascii) != value.length || !LDParseEndpoint(ascii, &endpoint)) return nil;
    if (tail) *tail = endpoint.tailscale;
    return [Utils addressAndPortToAddressPortString:[NSString stringWithUTF8String:endpoint.host] port:endpoint.port];
}

// HTTP provides the port and UUID. With a stored certificate, only the following
// pinned HTTPS response can authenticate the endpoint; there is no HTTP fallback.
static TemporaryHost *LDProbe(NSString *address, NSString *expected, NSData *certificate, NSString **error) {
    HttpManager *http = [[HttpManager alloc] initWithAddress:address httpsPort:0 serverCert:nil];
    ServerInfoResponse *reply = [ServerInfoResponse new];
    [http executeRequestSynchronously:[HttpRequest requestForResponse:reply withUrlRequest:[http newHttpServerInfoRequest:true]]];
    if (!reply.isStatusOk || ![reply getStringTag:TAG_UNIQUE_ID].length) {
        *error = @"主机无响应。请检查地址、Windows 和 Sunshine；跨网时也请检查 Tailscale。";
        return nil;
    }
    TemporaryHost *host = [TemporaryHost new];
    host.activeAddress = address;
    [reply populateHost:host];
    if (expected && ![expected isEqual:host.uuid]) {
        *error = @"此地址响应的是另一台电脑，请核对设备和地址。";
        return nil;
    }
    if (certificate) {
        host.serverCert = certificate;
        NSString *publicID = host.uuid;
        HttpManager *https = [[HttpManager alloc] initWithHost:host];
        reply = [ServerInfoResponse new];
        [https executeRequestSynchronously:[HttpRequest requestForResponse:reply withUrlRequest:[https newServerInfoRequest:true]]];
        if (!reply.isStatusOk || ![[reply getStringTag:TAG_UNIQUE_ID] isEqual:publicID]) {
            *error = @"无法验证已保存的主机身份。请检查主机证书和 HTTPS 服务；如已更换证书，请移除此设备再配对。";
            return nil;
        }
        [reply populateHost:host];
        if (host.pairState != PairStatePaired) {
            *error = @"主机未保留此次配对，请移除此设备后重新配对。";
            return nil;
        }
    }
    host.state = StateOnline;
    return host;
}

@interface LDPairAttempt : NSObject <PairCallback>
@property (copy) void (^pin)(NSString *);
@property (copy) void (^finish)(NSData *, NSString *);
@end
@implementation LDPairAttempt
- (void)startPairing:(NSString *)pin { dispatch_async(dispatch_get_main_queue(), ^{ self.pin(pin); }); }
- (void)pairSuccessful:(NSData *)cert { dispatch_async(dispatch_get_main_queue(), ^{ self.finish(cert,nil); }); }
- (void)pairFailed:(NSString *)message { dispatch_async(dispatch_get_main_queue(), ^{ self.finish(nil,message); }); }
- (void)alreadyPaired { [self pairFailed:@"请在 Sunshine 配对管理中核对此 iPad 的已有记录。"]; }
@end

@interface LDDevices : UIViewController <MDNSCallback>
@end

@implementation LDDevices {
    MDNSManager *_discovery;
    NSMutableDictionary<NSString *, NSDictionary *> *_devices;
    NSMutableDictionary<NSString *, NSData *> *_certs;
    NSString *_selected, *_status, *_route, *_lastApp;
    NSArray<TemporaryApp *> *_apps;
    UIStackView *_sidebar, *_detail;
    NSUInteger _epoch;
    BOOL _busy, _visible, _reconnect;
    UIAlertController *_pinAlert;
    HttpManager *_pairTransport;
    StreamConfiguration *_config;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:.055 green:.078 blue:.082 alpha:1];
    _devices = [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"ld.devices"] mutableCopy] ?: [NSMutableDictionary new];
    _certs = [NSMutableDictionary new];
    for (TemporaryHost *host in [[DataManager new] getHosts]) if (host.serverCert) _certs[host.uuid] = host.serverCert;
    _selected = [NSUserDefaults.standardUserDefaults stringForKey:@"ld.selected"];
    if (!_selected || !_devices[_selected]) _selected = [[_devices.allKeys sortedArrayUsingSelector:@selector(compare:)] firstObject];
    [CryptoManager generateKeyPairUsingSSL];
    _discovery = [[MDNSManager alloc] initWithCallback:self];
    _discovery.lookUpExternalAddress = NO;
    UIView *side = [UIView new], *detail = [UIView new];
    side.backgroundColor = [UIColor colorWithRed:.075 green:.105 blue:.115 alpha:1];
    UIStackView *split = [[UIStackView alloc] initWithArrangedSubviews:@[side,detail]];
    split.frame = self.view.bounds;
    split.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:split];
    [side.widthAnchor constraintEqualToAnchor:split.widthAnchor multiplier:.30].active = YES;
    _sidebar = LDColumn(side, 24);
    _detail = LDColumn(detail, 32);
    [self render];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
#if TARGET_OS_SIMULATOR && DEBUG
    if ([NSProcessInfo.processInfo.arguments containsObject:@"-LDSessionControlsSmoke"]) {
        LDRunSessionSmoke(self);
        return;
    }
#endif
    _visible = YES;
    [[self revealViewController] setPrimaryViewController:self];
    [_discovery forgetHosts];
    [_discovery searchForHosts];
    if (_selected) {
        if (_reconnect && _lastApp) {
            _reconnect = NO;
            [self connect:_lastApp];
        } else [self refresh:nil];
    }
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _visible = NO;
    [_discovery stopSearching];
}
- (void)save {
    [NSUserDefaults.standardUserDefaults setObject:_devices forKey:@"ld.devices"];
    [NSUserDefaults.standardUserDefaults setObject:_selected forKey:@"ld.selected"];
}
- (void)setField:(NSString *)name value:(id)value {
    NSMutableDictionary *record = [_devices[_selected] mutableCopy];
    record[name] = value;
    _devices[_selected] = record;
    [self save];
}
- (void)updateHost:(TemporaryHost *)discovered {
    NSString *address = LDNormalize(discovered.localAddress ?: discovered.ipv6Address, NULL);
    if (!address) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSString *error;
        TemporaryHost *host = LDProbe(address,nil,nil,&error);
        if (!host) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self->_visible) return;
            NSDictionary *record = self->_devices[host.uuid];
            if (record) {
                NSData *cert = self->_certs[host.uuid];
                if (!cert || [record[LDBonjour] isEqual:address] || [record[LDLan] isEqual:address]) return;
                // DHCP may have reassigned the address. Authenticate before saving it.
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                    NSString *failure = nil;
                    if (!LDProbe(address, host.uuid, cert, &failure)) return;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (!self->_visible || self->_devices[host.uuid] != record ||
                            ![self->_certs[host.uuid] isEqual:cert]) return;
                        NSMutableDictionary *updated = [record mutableCopy];
                        updated[LDBonjour] = address;
                        self->_devices[host.uuid] = updated;
                        [self save];
                        if ([self->_selected isEqual:host.uuid] && !self->_busy) [self refresh:nil];
                    });
                });
                return;
            }
            self->_devices[host.uuid] = @{@"name":host.name ?: address, LDBonjour:address};
            BOOL first = !self->_selected;
            if (first) self->_selected = host.uuid;
            [self save];
            [self render];
            if (first && !self->_busy) [self refresh:nil];
        });
    });
}
- (void)showQrScanner {
    if (_busy || self.presentedViewController) return;
    LDQrScanViewController *scanner = [LDQrScanViewController new];
    scanner.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:scanner animated:YES completion:nil];
}
- (void)render {
    LDClear(_sidebar); LDClear(_detail);
    __weak LDDevices *weak = self;
    [_sidebar addArrangedSubview:LDLabel(@"轻连",32,YES)];
    [_sidebar addArrangedSubview:LDLabel(@"我的设备",18,YES)];
    NSArray *ids = [_devices.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [self->_devices[a][@"name"] localizedStandardCompare:self->_devices[b][@"name"]];
    }];
    for (NSString *uid in ids) {
        [_sidebar addArrangedSubview:LDButton(_devices[uid][@"name"], [uid isEqual:_selected], ^{
            [weak selectDevice:uid];
        })];
    }
    if ([LDQrScanViewController hasCamera]) {
        [_sidebar addArrangedSubview:LDButton(@"扫描电脑邀请", NO, ^{ [weak showQrScanner]; })];
    }
    [_sidebar addArrangedSubview:LDButton(@"＋ 手动添加设备",NO,^{ [weak editAddress:NO]; })];
    _sidebar.userInteractionEnabled = !_busy;
    _detail.userInteractionEnabled = !_busy;
    if (!_selected) {
        [_detail addArrangedSubview:LDLabel(@"添加你的 Windows 电脑",26,YES)];
        [_detail addArrangedSubview:LDLabel(@"在电脑上启动 Sunshine。同网设备会自动出现，异地连接可添加 Tailscale IP 或 MagicDNS 完整名称。",17,NO)];
        return;
    }
    NSDictionary *record = _devices[_selected];
    [_detail addArrangedSubview:LDLabel(record[@"name"],32,YES)];
    [_detail addArrangedSubview:LDLabel(_status ?: @"检测中…",17,NO)];
    [_detail addArrangedSubview:LDButton(@"进入桌面",YES,^{ [weak connect:@"desktop"]; })];
    [_detail addArrangedSubview:LDButton(@"设备与地址设置",NO,^{ [weak options]; })];
    if (!_apps.count) return;
    NSArray *pins = record[@"pins"] ?: @[];
    if (pins.count) [_detail addArrangedSubview:LDLabel(@"快速启动",21,YES)];
    for (TemporaryApp *app in _apps) if ([pins containsObject:app.id]) {
        [_detail addArrangedSubview:LDButton(app.name,NO,^{ [weak connect:app.id]; })];
    }
    [_detail addArrangedSubview:LDLabel(@"已发布的应用",21,YES)];
    for (TemporaryApp *app in _apps) {
        UIButton *launch = LDButton(app.name,NO,^{ [weak connect:app.id]; });
        BOOL pinned = [pins containsObject:app.id];
        UIButton *pin = LDButton(pinned ? @"取消固定" : @"固定",NO,^{
            [weak togglePin:app.id];
        });
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[launch,pin]];
        row.spacing = 8;
        [pin.widthAnchor constraintEqualToConstant:100].active = YES;
        [_detail addArrangedSubview:row];
    }
}
- (void)selectDevice:(NSString *)uid {
    _selected = uid; _apps = nil; _status = nil; _lastApp = nil;
    [self save]; [self refresh:nil];
}
- (void)togglePin:(NSString *)identifier {
    NSMutableArray *pins = [_devices[_selected][@"pins"] mutableCopy] ?: [NSMutableArray new];
    if ([pins containsObject:identifier]) [pins removeObject:identifier]; else [pins addObject:identifier];
    [self setField:@"pins" value:pins];
    [self render];
}
- (void)options {
    NSDictionary *record = _devices[_selected];
    NSString *message = [NSString stringWithFormat:@"局域网  %@\n自动发现  %@\nTailscale  %@",record[LDLan] ?: @"未添加",record[LDBonjour] ?: @"未发现",record[LDTail] ?: @"未添加"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:record[@"name"] message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"添加或更新地址" style:0 handler:^(UIAlertAction *action){ [self editAddress:YES]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"修改设备名称" style:0 handler:^(UIAlertAction *action){
        UIAlertController *edit = [UIAlertController alertControllerWithTitle:@"设备名称" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [edit addTextFieldWithConfigurationHandler:^(UITextField *field){field.text = record[@"name"];}];
        [edit addAction:[UIAlertAction actionWithTitle:@"保存" style:0 handler:^(UIAlertAction *save){
            NSString *name = [edit.textFields.firstObject.text trim];
            if (name.length) [self setField:@"name" value:name];
            [self render];
        }]];
        [edit addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:edit animated:YES completion:nil];
    }]];
    if (_apps.count) [a addAction:[UIAlertAction actionWithTitle:@"重新指定桌面" style:0 handler:^(UIAlertAction *action){[self pickDesktop:NO];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"从此 iPad 移除设备" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){
        for (TemporaryHost *host in [[DataManager new] getHosts]) if ([host.uuid isEqual:self->_selected]) [[DataManager new] removeHost:host];
        [self->_certs removeObjectForKey:self->_selected];
        [self->_devices removeObjectForKey:self->_selected];
        self->_selected = [[self->_devices.allKeys sortedArrayUsingSelector:@selector(compare:)] firstObject];
        self->_apps = nil; self->_lastApp = nil; self->_status = nil;
        [self save];
        if (self->_selected) [self refresh:nil]; else [self render];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)editAddress:(BOOL)existing {
    NSString *expected = existing ? _selected : nil;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:existing ? @"设置连接地址" : @"添加设备" message:@"支持局域网 IP、Tailscale IP 和完整 MagicDNS 名称。使用自定义跨网域名时可手动指定 Tailscale。" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"IP 或 MagicDNS 完整名称，可含端口";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    for (NSNumber *forceTail in @[@NO,@YES]) [a addAction:[UIAlertAction actionWithTitle:forceTail.boolValue ? @"作为 Tailscale 地址添加" : @"添加" style:0 handler:^(UIAlertAction *action) {
        BOOL isTail = NO;
        NSString *address = LDNormalize(a.textFields.firstObject.text, &isTail);
        if (!address) { LDMessage(self,@"地址格式有误",@"请填写主机名、IPv4 或 [IPv6]，可附端口号。"); return; }
        NSString *kind = isTail || forceTail.boolValue ? LDTail : LDLan;
        NSDictionary *certs = [self->_certs copy];
        self->_busy = YES; self->_status = @"正在验证地址…"; [self render];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
            NSString *error = nil;
            TemporaryHost *host = LDProbe(address,expected,expected ? certs[expected] : nil,&error);
            if (host && !expected && certs[host.uuid]) host = LDProbe(address,host.uuid,certs[host.uuid],&error);
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_busy = NO;
                if (!host) { self->_status = error; [self render]; LDMessage(self,@"无法添加此地址",error); return; }
                NSDictionary *record = self->_devices[host.uuid];
                if (record && !self->_certs[host.uuid] && ![record[kind] isEqual:address] && ![record[LDBonjour] isEqual:address]) {
                    self->_status = @"先通过原地址配对，再添加第二条路径。"; [self render]; return;
                }
                self->_selected = host.uuid;
                if (!record) self->_devices[host.uuid] = @{@"name":host.name ?: address};
                [self setField:kind value:address];
                [self selectDevice:host.uuid];
            });
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)refresh:(void (^)(TemporaryHost *))completion {
    NSUInteger epoch = ++_epoch;
    NSString *uid = _selected;
    if (!uid) return;
    NSDictionary *record = _devices[uid];
    NSData *cert = _certs[uid];
    _busy = YES; _status = @"检测中…"; _apps = nil; [self render];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSString *error = nil, *route = nil, *identityError = nil;
        TemporaryHost *host = nil;
        NSMutableSet *tried = [NSMutableSet set];
        for (NSString *kind in @[LDLan,LDBonjour,LDTail]) if (record[kind] && ![tried containsObject:record[kind]]) {
            [tried addObject:record[kind]];
            host = LDProbe(record[kind],uid,cert,&error);
            if (host) { route = [kind isEqual:LDBonjour] ? LDLan : kind; break; }
            if (error && ![error hasPrefix:@"主机无响应"]) identityError = error;
        }
        NSArray *apps = nil;
        if (host && cert) {
            HttpManager *https = [[HttpManager alloc] initWithHost:host];
            AppListResponse *reply = [AppListResponse new];
            [https executeRequestSynchronously:[HttpRequest requestForResponse:reply withUrlRequest:https.newAppListRequest]];
            if (reply.isStatusOk && reply.getAppList != nil) {
                apps = [[reply.getAppList allObjects] sortedArrayUsingSelector:@selector(compareName:)];
                for (TemporaryApp *app in apps) app.host = host;
            } else error = @"应用列表读取失败，请检查 Sunshine 后重试。";
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (epoch != self->_epoch || ![uid isEqual:self->_selected]) return;
            self->_busy = NO; self->_apps = apps; self->_route = route;
            if (!host) self->_status = identityError ?: error ?: @"主机无响应";
            else if (!cert) self->_status = @"等待配对 · 点「进入桌面」获取 PIN";
            else if (!apps) self->_status = error;
            else self->_status = [NSString stringWithFormat:@"可连接 · %@ · %@",route,host.activeAddress];
            [self render];
            if (completion && host && (!cert || apps)) completion(host);
        });
    });
}
- (void)connect:(NSString *)target {
    [self refresh:^(TemporaryHost *host) {
        if (!self->_certs[host.uuid]) { [self pair:host target:target]; return; }
        BOOL desktop = [target isEqual:@"desktop"];
        NSString *appID = desktop ? self->_devices[host.uuid][@"desktop"] : target;
        for (TemporaryApp *app in self->_apps) if ([app.id isEqual:appID]) {
            [self start:app]; return;
        }
        if (desktop) [self pickDesktop:YES];
        else LDMessage(self,@"目标应用已移除",@"请从最新的已发布应用中重新选择。");
    }];
}
- (void)pickDesktop:(BOOL)launch {
    if (!_apps.count) { LDMessage(self,@"没有已发布的应用",@"请在 Sunshine 中发布桌面。"); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"选择桌面对应的应用" message:@"保存后即可通过「进入桌面」连接。" preferredStyle:UIAlertControllerStyleAlert];
    for (TemporaryApp *app in _apps) [a addAction:[UIAlertAction actionWithTitle:app.name style:0 handler:^(UIAlertAction *action){
        [self setField:@"desktop" value:app.id];
        if (launch) [self start:app];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)start:(TemporaryApp *)app {
    if (app.host.currentGame.intValue && ![app.host.currentGame isEqual:app.id]) {
        for (TemporaryApp *active in _apps) if ([active.id isEqual:app.host.currentGame]) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"主机已有会话" message:active.name preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"继续当前应用" style:0 handler:^(UIAlertAction *action){[self start:active];}]];
            [a addAction:[UIAlertAction actionWithTitle:@"返回" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil]; return;
        }
        LDMessage(self,@"主机已有会话",@"请先在电脑上结束当前应用。"); return;
    }
    _config = [MainFrameViewController configurationForApp:app];
    _config.linkDeskRoute = _route;
    _config.linkDeskUUID = app.host.uuid;
    _config.gamepadMask = [ControllerSupport getConnectedGamepadMask:_config];
    LDApplyQuality(_config);
    _lastApp = app.id;
    [self performSegueWithIdentifier:@"createStreamFrame" sender:nil];
}
- (void)prepareForSegue:(UIStoryboardSegue *)segue sender:(id)sender {
    StreamFrameViewController *stream = (StreamFrameViewController *)segue.destinationViewController;
    stream.streamConfig = _config;
    __weak LDDevices *weak = self;
    stream.linkDeskRetry = ^{ [weak requestReconnect]; };
}
- (void)requestReconnect { _reconnect = YES; }
- (void)pair:(TemporaryHost *)host target:(NSString *)target {
    NSUInteger epoch = ++_epoch;
    _busy = YES; [self render];
    _pairTransport = [[HttpManager alloc] initWithHost:host];
    LDPairAttempt *attempt = [LDPairAttempt new];
    attempt.pin = ^(NSString *pin){
        if (epoch != self->_epoch) return;
        self->_pinAlert = [UIAlertController alertControllerWithTitle:@"在 Windows 上批准配对" message:[NSString stringWithFormat:@"打开 Sunshine 管理页的 PIN 页面，输入 %@",pin] preferredStyle:UIAlertControllerStyleAlert];
        [self->_pinAlert addAction:[UIAlertAction actionWithTitle:@"取消配对" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action){
            self->_epoch++; [self->_pairTransport cancelRequests]; self->_pairTransport = nil;
            self->_pinAlert = nil; self->_busy = NO; self->_status = @"iPad 已取消配对。如果重试时提示有待处理的 PIN，请先在 Sunshine 配对页取消旧请求。"; [self render];
        }]];
        [self presentViewController:self->_pinAlert animated:YES completion:nil];
    };
    attempt.finish = ^(NSData *cert,NSString *error){
        if (epoch != self->_epoch) return;
        self->_pairTransport = nil;
        LDWork finish = ^{
            if (epoch != self->_epoch || ![host.uuid isEqual:self->_selected]) return;
            self->_busy = NO;
            if (!cert) { self->_status = error ?: @"配对失败，请重试。"; [self render]; return; }
            self->_certs[host.uuid] = cert;
            host.serverCert = cert; host.pairState = PairStatePaired;
            [[DataManager new] updateHost:host];
            [self connect:target];
        };
        UIAlertController *alert = self->_pinAlert; self->_pinAlert = nil;
        if (alert.presentingViewController) [alert dismissViewControllerAnimated:YES completion:finish]; else finish();
    };
    PairManager *op = [[PairManager alloc] initWithManager:_pairTransport clientCert:[CryptoManager readCertFromFile] callback:attempt];
    [[NSOperationQueue new] addOperation:op];
}
@end
