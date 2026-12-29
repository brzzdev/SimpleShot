// PROTOTYPE, throwaway. Holds a 2x virtual display open, for a VM whose own display is 1x. Private API.
#import <AppKit/AppKit.h>
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned)width height:(unsigned)height refreshRate:(double)refreshRate;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(strong) NSArray *modes;
@property unsigned hiDPI;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property(strong) dispatch_queue_t queue;
@property(strong) NSString *name;
@property unsigned maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end
int main(void) {
	@autoreleasepool {
		CGVirtualDisplayDescriptor *descriptor = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
		descriptor.queue = dispatch_get_main_queue();
		descriptor.name = @"Prototype";
		descriptor.maxPixelsWide = 3456;
		descriptor.maxPixelsHigh = 2234;
		descriptor.sizeInMillimeters = CGSizeMake(345, 223);
		descriptor.productID = 0x1234;
		descriptor.vendorID = 0x3456;
		descriptor.serialNum = 1;
		static CGVirtualDisplay *display;
		display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
		CGVirtualDisplaySettings *settings = [NSClassFromString(@"CGVirtualDisplaySettings") new];
		settings.hiDPI = 1;
		settings.modes = @[ [[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:1728 height:1117 refreshRate:60] ];
		NSLog(@"applied %d", [display applySettings:settings]);
		dispatch_main();
	}
}
