//
//  NSImage+SLTStatusItemImage.m
//  SLTStatusItemUI
//
//

#import "NSImage+SLTStatusItemImage.h"
#import <SLTCommon/SLTCommon.h>
#import "NSURL+SLTStatusItemImage.h"

const NSImageName SLTStatusItemActiveImageName = @"ActiveIcon";
const NSImageName SLTStatusItemInactiveImageName = @"InactiveIcon";

@implementation NSImage (SLTStatusItemImage)

#pragma mark - Default Icon Images

+ (NSImage *)slt_defaultActiveIconImage
{
    return [self desktopSymbolWithLitScreen:YES];
}

+ (NSImage *)slt_defaultInactiveIconImage
{
    return [self desktopSymbolWithLitScreen:NO];
}

// The symbol draws its screen as a translucent layer, which looks lit. A palette
// configuration with one color for both layers makes the screen the same as the
// body, which looks switched off.
+ (NSImage *)desktopSymbolWithLitScreen:(BOOL)litScreen
{
    NSImage *image = [NSImage imageWithSystemSymbolName:@"desktopcomputer" accessibilityDescription:nil];
    if(!litScreen)
    {
        Auto configuration = [NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.blackColor, NSColor.blackColor]];
        image = [image imageWithSymbolConfiguration:configuration];
    }
    image.template = YES;
    return image;
}

#pragma mark - Pulse Frames

// Each frame makes macOS copy the icon to the menu bar process. At 20 frames a second
// that cost about 19 % CPU, at 10 about 9 %. Fewer frames make the fade visibly step.
const NSUInteger SLTStatusItemPulseFramesPerSecond = 10;

NSUInteger SLTStatusItemPulseFrameCountForDuration(NSTimeInterval duration)
{
    Auto count = (NSUInteger)llround(duration * (double)SLTStatusItemPulseFramesPerSecond);
    return MIN(MAX(count, 8u), 200u);
}

// The pulse has to be visible against the icon itself. The screen is a hole in the body, so it
// is drawn straight onto the menu bar. A screen that only fades in transparency would blend
// into the bar. So the screen is opaque, and its color moves between the body color and its opposite.
static NSColor *SLTResolvedColor(NSColor *color)
{
    // Dynamic colors are resolved here, against the appearance the image is drawn with.
    return [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace] ?: color;
}

// The opposite of the body: black on a white body and white on a dark one.
static NSColor *SLTOppositeColor(NSColor *bodyColor)
{
    return SLTResolvedColor(bodyColor.brightnessComponent > 0.5 ? NSColor.blackColor : NSColor.whiteColor);
}

+ (NSArray<NSImage *> *)slt_defaultPulseFramesForColor:(SLTMenuBarIconColor)color frameCount:(NSUInteger)frameCount
{
    Auto symbolSize = [NSImage imageWithSystemSymbolName:@"desktopcomputer" accessibilityDescription:nil].size;
    Auto frames = [NSMutableArray<NSImage *> arrayWithCapacity:frameCount];

    for(NSUInteger index = 0; index < frameCount; index++)
    {
        // The pulse starts at full strength and fades to a tenth and back, along a cosine curve
        // so it eases at both ends.
        Auto phase = 2.0 * M_PI * (double)index / (double)frameCount;
        Auto strength = (CGFloat)(0.55 + 0.45 * cos(phase));

        Auto frame = [NSImage imageWithSize:symbolSize flipped:NO drawingHandler:^BOOL(NSRect rect) {
            // Plain colors are chosen here, from the appearance this frame is drawn with.
            // The symbol renderer then has no dynamic color to resolve.
            Auto match = [NSAppearance.currentDrawingAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
            Auto darkMenuBar = [match isEqualToString:NSAppearanceNameDarkAqua];

            // Follow system is white on a dark menu bar and black on a light one.
            NSColor *bodyColor = darkMenuBar ? NSColor.whiteColor : NSColor.blackColor;
            if(color == SLTMenuBarIconColorWhite) { bodyColor = NSColor.whiteColor; }
            if(color == SLTMenuBarIconColorDark) { bodyColor = NSColor.blackColor; }
            bodyColor = SLTResolvedColor(bodyColor);

            Auto screenColor = [bodyColor blendedColorWithFraction:strength ofColor:SLTOppositeColor(bodyColor)] ?: bodyColor;
            Auto configuration = [NSImageSymbolConfiguration configurationWithPaletteColors:@[bodyColor, screenColor]];
            Auto symbol = [[NSImage imageWithSystemSymbolName:@"desktopcomputer" accessibilityDescription:nil] imageWithSymbolConfiguration:configuration];
            [symbol drawInRect:rect];
            return YES;
        }];
        frame.template = NO;
        [frames addObject:frame];
    }
    return [frames copy];
}

#pragma mark - Icon Color

+ (NSImage *)slt_menuBarIconImageFromTemplateImage:(NSImage *)templateImage color:(SLTMenuBarIconColor)color
{
    if(color == SLTMenuBarIconColorFollowSystem)
    {
        return templateImage;
    }

    Auto fillColor = (color == SLTMenuBarIconColorDark) ? NSColor.blackColor : NSColor.whiteColor;

    // The drawing handler runs at the resolution of the screen, so the icon stays sharp
    // on every display. Source-atop keeps the shape and the translucent parts of the
    // template image and only replaces its color.
    Auto image = [NSImage imageWithSize:templateImage.size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [templateImage drawInRect:rect];
        [fillColor set];
        NSRectFillUsingOperation(rect, NSCompositingOperationSourceAtop);
        return YES;
    }];
    image.template = NO;
    return image;
}

#pragma mark - Custom Icon Images

+ (NSImage *)slt_customActiveIconImage
{
    return [self customIconNamed:SLTStatusItemActiveImageName];
}

+ (NSImage *)slt_customInactiveIconImage
{
    return [self customIconNamed:SLTStatusItemInactiveImageName];
}

#pragma mark -

+ (NSImage *)customIconNamed:(NSImageName)imageName
{
    NSParameterAssert(imageName);
    
    Auto fileURL = [NSURL slt_iconImageFileURLWithName:imageName isRetinaIcon:NO];
    Auto image = [[NSImage alloc] initWithContentsOfURL:fileURL];
    image.template = YES;
    
    Auto retinaFileURL = [NSURL slt_iconImageFileURLWithName:imageName isRetinaIcon:YES];
    Auto retinaRep = [NSImageRep imageRepWithContentsOfURL:retinaFileURL];
    if(retinaRep != nil)
    {
        [image addRepresentation:retinaRep];
    }
    
    return image;
}

@end

BOOL SLTCustomIconImageFilesExist()
{
    return SLTCustomIconImageFileExists(SLTStatusItemActiveImageName, NO)
    && SLTCustomIconImageFileExists(SLTStatusItemActiveImageName, YES)
    && SLTCustomIconImageFileExists(SLTStatusItemInactiveImageName, NO)
    && SLTCustomIconImageFileExists(SLTStatusItemInactiveImageName, YES);
}
