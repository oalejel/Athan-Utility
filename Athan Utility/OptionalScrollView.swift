//
//  OptionalScrollView.swift
//  Athan Utility
//
//  Created by Omar Al-Ejel on 4/18/24.
//  Copyright © 2024 Omar Alejel. All rights reserved.
//

import SwiftUI

// Wraps content in a scrollview if we are using a compact iphone height
//  or increased accessibility size
struct OptionalScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.sizeCategory) var sizeCategory

    var body: some View {
        if shouldUseScrollView() {
            ScrollView(.vertical) {
                content
            }
        } else if #available(iOS 16.0, *) {
            // Scroll only when the content doesn't fit the space the window actually
            // gives it. Window size, not screen size: on iPhone Duo the window moves
            // between two displays, and in iPad split view it's a fraction of the screen.
            ViewThatFits(in: .vertical) {
                content
                ScrollView(.vertical) {
                    content
                }
            }
        } else {
            content
        }
    }

    private func shouldUseScrollView() -> Bool {
        let isAccessibilitySize = sizeCategory.isAccessibilityCategory
        let smallFonts: Set<ContentSizeCategory> = Set([.small, .extraSmall, .medium])
        let isLargeFont = !smallFonts.contains(sizeCategory)

        let iPhone14ProHeight: CGFloat = 800

        // iOS 15 has no ViewThatFits, so fall back to checking the screen height
        // against an iPhone 14 Pro's.
        if #unavailable(iOS 16.0), UIScreen.main.bounds.height < iPhone14ProHeight {
            return true
        }

        // Check if accessibility sizes are larger than usual
        if isAccessibilitySize || isLargeFont {
            return true
        }

        return false
    }
}
