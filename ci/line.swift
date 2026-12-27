import AppKit

func look(_ view: NSView) -> NSAppearance.Name? { view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) }
