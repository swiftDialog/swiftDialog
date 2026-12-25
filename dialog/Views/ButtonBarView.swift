//
//  ButtonView.swift
//  dialog
//
//  Created by Bart Reardon on 10/3/21.
//

import Foundation
import SwiftUI
import Combine

struct ButtonBarView: View {

    @ObservedObject var observedData: DialogUpdatableContent

    var progressSteps: CGFloat = appDefaults.timerDefaultSeconds

    var buttonCentreStyle: Bool = false
    var buttonStackStyle: Bool = false

    var defaultExit: Int32 = 0
    var cancelExit: Int32 = 2
    var infoExit: Int32 = 3

    init(observedDialogContent: DialogUpdatableContent) {
        self.observedData = observedDialogContent

        buttonCentreStyle = ["centre","center","centred","centered"].contains(observedDialogContent.args.buttonStyle.value)
        buttonStackStyle = ["stack"].contains(observedDialogContent.args.buttonStyle.value)

        if observedDialogContent.args.timerBar.present {
            progressSteps = observedDialogContent.args.timerBar.value.floatValue()
        }

    }

    var body: some View {

        let buttonLayout = (buttonStackStyle ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout()))

        buttonLayout {
            if buttonCentreStyle {
                Spacer()
            }
            if !buttonStackStyle && !buttonCentreStyle {
                // only show this content if not in stack or centre mode
                HStack {
                    // info button or text
                    if observedData.args.infoText.present {
                        Text(observedData.args.infoText.value)
                            .foregroundColor(.secondary.opacity(0.7))
                    } else if (observedData.args.infoButtonOption.present ||
                               observedData.args.buttonInfoTextOption.present) &&
                                !observedData.args.miniMode.present {

                        NewButton(label: observedData.args.buttonInfoTextOption.value == "nil" ? "" : observedData.args.buttonInfoTextOption.value,
                                    symbolName: observedData.args.buttonInfoSymbol.value,
                                    symbolIsVisible: observedData.args.buttonInfoSymbol.present,
                                    keyboardShortcut: .init(.end),
                                    buttonFontSize: observedData.appProperties.buttonTextSize,
                                    buttonStyle: observedData.appProperties.buttonSize,
                                    action: observedData.args.buttonInfoActionOption.value,
                                    shouldQuit: observedData.args.quitOnInfo.present,
                                    exitCode: 3,
                                    observedData: observedData
                        )
                        // re-parse the symbol spec when it changes (e.g. live builder edits)
                        .id(observedData.args.buttonInfoSymbol.value)
                    }
                    if observedData.args.timerBar.present {
                        TimerView(progressSteps: progressSteps, visible: !observedData.args.hideTimerBar.present, observedDialogContent: observedData)
                            .frame(alignment: .bottom)
                    }
                }
            }

            if !buttonStackStyle && !buttonCentreStyle {
                Spacer()
            }

            // Additional Buttons can go here if we implement it

            // Define an array of buttons for display
            // In cards mode: button1 = Next (or Finish on last card), button2 = Previous
            let buttonArray: [AnyView]   = [
                // Button 2: Cancel in normal mode, Previous in cards mode
                AnyView(NewButton(label: cardState.isWizardMode
                          ? (cardState.isFirstCard ? "" : observedData.args.cardsPreviousButtonText.value)
                          : (observedData.args.button2TextOption.value == "nil" ? "" : observedData.args.button2TextOption.value),
                          isVisible: cardState.isWizardMode
                          ? !cardState.isFirstCard
                          : (observedData.args.button2Option.present || observedData.args.button2TextOption.present),
                          isDisabled: cardState.isWizardMode
                          ? false
                          : observedData.args.button2Disabled.present,
                          enableOnChangeOf: $observedData.args.button2Disabled.present,
                          isStacked: buttonStackStyle,
                          symbolName: cardState.isWizardMode ? "" : observedData.args.button2Symbol.value,
                          symbolIsVisible: cardState.isWizardMode ? false : observedData.args.button2Symbol.present,
                          keyboardShortcut: observedData.appProperties.button2DefaultAction,
                          buttonFontSize: observedData.appProperties.buttonTextSize,
                          buttonStyle: observedData.appProperties.buttonSize,
                          isCardsPreviousButton: cardState.isWizardMode && !cardState.isFirstCard,
                          shouldQuit: cardState.isWizardMode ? false : true,
                          exitCode: 2,
                          observedData: observedData
                ).id(cardState.isWizardMode ? "" : observedData.args.button2Symbol.value)),
                // Button 1: OK in normal mode, Next/Finish in cards mode
                AnyView(NewButton(label: cardState.isWizardMode
                          ? (cardState.isLastCard ? (observedData.args.button1TextOption.value == appDefaults.button1Default ? "Finish".localized : observedData.args.button1TextOption.value) : observedData.args.cardsNextButtonText.value)
                          : (observedData.args.button1TextOption.value == "nil" ? "" : observedData.args.button1TextOption.value),
                          isVisible: (observedData.args.button1TextOption.value != "none"),
                          isDisabled: observedData.args.button1Disabled.present,
                          enableOnTimer: (observedData.args.timerBar.present && !observedData.args.hideTimerBar.present),
                          enableOnChangeOf: $observedData.args.button1Disabled.present,
                          isStacked: buttonStackStyle,
                          symbolName: observedData.args.button1Symbol.value,
                          symbolIsVisible: observedData.args.button1Symbol.present,
                          keyboardShortcut: observedData.appProperties.button1DefaultAction,
                          buttonFontSize: observedData.appProperties.buttonTextSize,
                          buttonStyle: observedData.appProperties.buttonSize,
                          action: button1Action(observedData.args).action,
                          isShellCommand: button1Action(observedData.args).isShell,
                          isCardsNextButton: cardState.isWizardMode,
                          isNavigationDoneButton: cardState.isNavigationStyle,
                          shouldQuit: cardState.isWizardMode ? cardState.isLastCard : true,
                          exitCode: 0,
                          observedData: observedData
                ).id(observedData.args.button1Symbol.value))
            ]

            // if displaying stack style, reverse the order so the default button is at the bottom
            ForEach(buttonStackStyle ? buttonArray.indices.reversed() : Array(buttonArray.indices), id: \.self) { index in
                buttonArray[index]
            }

            // Show timer bar for stack/centre styles (default style shows it in the HStack above)
            if (buttonStackStyle || buttonCentreStyle) && observedData.args.timerBar.present {
                TimerView(progressSteps: progressSteps, visible: !observedData.args.hideTimerBar.present, observedDialogContent: observedData, stacked: buttonStackStyle)
            }

            // Help Button
            if !buttonStackStyle && !buttonCentreStyle {
                HelpButton(
                    showHelpButton: observedData.args.helpMessage.present,
                    showHelpSheet: $observedData.appProperties.showHelpMessage,
                    helpMessage: observedData.args.helpMessage.value,
                    alignment: observedData.appProperties.helpAlignment,
                    helpImagePath: observedData.args.helpImage.present ? observedData.args.helpImage.value : "",
                    helpSheetButtonText: observedData.args.helpSheetButton.value
                )
            }

            if buttonCentreStyle {
                Spacer()
            }

        }

    }
}

struct HelpButton: View {
    let showHelpButton: Bool
    @Binding var showHelpSheet: Bool
    let helpMessage: String
    let alignment: TextAlignment
    let helpImagePath: String
    let helpSheetButtonText: String

    var body: some View {
        if showHelpButton {
            Button(action: {
                showHelpSheet.toggle()
            }, label: {
                ZStack {
                    Circle()
                        .foregroundColor(.white)
                    Circle()
                        .stroke(lineWidth: 2)
                        .foregroundColor(.secondaryBackground)
                    Text("?")
                        .font(.system(size: 16))
                        .foregroundColor(.accentColor)
                }
                .frame(width: 22, height: 22)
            })
            .focusable(false)
            .buttonStyle(HelpButtonStyle())
            .sheet(isPresented: $showHelpSheet) {
                HelpView(
                    helpMessage: helpMessage,
                    alignment: alignment,
                    helpImagePath: helpImagePath,
                    helpSheetButtonText: helpSheetButtonText,
                    showHelp: $showHelpSheet
                )
                .background(WindowAccessor { window in
                    window?.canBecomeVisibleWithoutLogin = true
                })
            }
        }
    }
}

struct HelpButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .help(String("Click for additional information".localized))
            .onHover { inside in
                if inside {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
    }
}

struct NewButton: View {

    var label: String
    var isVisible: Bool = true
    @State var isDisabled: Bool = false
    var enableOnTimer: Bool = false
    var enableOnChangeOf: Binding<Bool>?
    var isStacked: Bool = false
    @State var symbolName: String = ""
    @State var symbolPosition: IconPosition = .leading
    var symbolIsVisible: Bool = false
    @State var symbolRenderingMode: SymbolRenderingMode = .monochrome
    @State var symbolColour: Color = .primary
    @State var symbolSize: CGFloat = 16
    var keyboardShortcut: KeyboardShortcut = .init(.return)
    var buttonMinWidth: CGFloat = 40
    @State var buttonFontSize: CGFloat?
    var buttonStyle: ControlSize = .regular
    var action: String = ""
    var isShellCommand: Bool = false
    var isCardsNextButton: Bool = false      // Cards mode: this is the Next/Finish button
    var isCardsPreviousButton: Bool = false  // Cards mode: this is the Previous button
    var isNavigationDoneButton: Bool = false // Navigation style: dismisses once every page is complete
    var shouldQuit: Bool = false
    var exitCode: Int32 = 0
    @ObservedObject var observedData: DialogUpdatableContent

    @State private var symbolColour2: Color = .clear
    @State private var symbolColour3: Color = .clear

    // Connectable timer: it stays dormant (no run-loop wakeups) until connect() is
    // called, which we only do when this button actually uses the timer behaviour.
    // Held as @State so the publisher instance is stable across re-renders; otherwise
    // a re-render (e.g. textfield edits mutating observedData) would swap in a fresh,
    // unconnected publisher that onReceive binds to, and the tick would never fire.
    @State private var timer = Timer.publish(every: 3.0, on: .main, in: .common)
    @State private var timerCancellable: Cancellable?

    @FocusState private var isFocused: Bool
    @State private var needsFocusRefresh = false

    private func symbolProcessing() {
        // Accept a JSON object as the symbol value and normalise it to the legacy comma form
        // (e.g. {"name":"gear","colour":"red"} -> "gear,colour=red"). Non-JSON values are
        // returned unchanged, so the existing comma-separated form is unaffected.
        symbolName = normalizedButtonSymbol(symbolName)

        // Populate symbol properties from name
        let symbolParts = symbolName.split(separator: ",").map { $0.lowercased() }
        guard let firstName = symbolParts.first else { return }
        symbolName = firstName

        // Check last two parts for position and rendering mode
        for part in symbolParts.dropFirst() {
            if let position = part.toSymbolPosition {
                self.symbolPosition = position
            }
            if let renderingMode = part.toSymbolRenderingMode {
                self.symbolRenderingMode = renderingMode
            }
            if part.starts(with: "size=") {
                self.symbolSize = Double(part.split(separator: "=").last ?? "16") ?? 16
            }
            if part.prefixMatch(of: /colou?r=/) != nil {
                self.symbolColour = Color(argument: part.split(separator: "=").last?.lowercased() ?? "primary")
            }
            if part.starts(with: "palette=") {
                self.symbolRenderingMode = .palette
                let paletteColours = part.split(separator: "=").last!.split(separator: "-").map { $0.lowercased() }
                switch paletteColours.count {
                    case 1: self.symbolColour = Color(argument: paletteColours[0])
                    case 2: self.symbolColour = Color(argument: paletteColours[0]); self.symbolColour2 = Color(argument: paletteColours[1])
                    case 3: self.symbolColour = Color(argument: paletteColours[0]); self.symbolColour2 = Color(argument: paletteColours[1]); self.symbolColour3 = Color(argument: paletteColours[2])
                    default: break
                }
            }
        }
        needsFocusRefresh = true
    }

    var body: some View {
        if isVisible {
            // .top and .bottom force VStack, otherwise HStack
            let symbolLayout = (symbolPosition == .top || symbolPosition == .bottom) ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())

            Button(action: {
                // Navigation style: only dismiss once every page is complete
                if isNavigationDoneButton && cardState.isNavigationStyle {
                    if observedData.validateNavigationForDismissal() {
                        buttonAction(action: action, exitCode: exitCode, executeShell: isShellCommand, shouldQuit: true, observedObject: observedData, isCardsMode: true)
                    }
                // Handle cards mode navigation
                } else if isCardsNextButton && cardState.isWizardMode {
                    // Validate required fields before advancing or finishing
                    let validation = validateRequiredFields(observedObject: observedData)
                    if !validation.isValid {
                        // Show validation error sheet
                        observedData.sheetErrorMessage = validation.errorMessage
                        observedData.showSheet = true
                        return
                    }
                    
                    // Execute onAdvance callback if configured
                    if appArguments.onAdvance.present && !appArguments.onAdvance.value.isEmpty {
                        let currentInput = observedData.collectCurrentUserInput()
                        let cardId = cardState.currentCard?.configuration["cardId"].string
                        let callbackResult = executeOnAdvanceCallback(
                            command: appArguments.onAdvance.value,
                            cardIndex: cardState.currentCardIndex,
                            cardId: cardId,
                            input: currentInput
                        )
                        
                        if !callbackResult.success {
                            // Callback failed - show error and don't advance
                            observedData.sheetErrorMessage = callbackResult.errorMessage
                            observedData.showSheet = true
                            return
                        }
                    }
                    
                    // Next button in cards mode
                    if cardState.isLastCard {
                        // On last card, collect input and quit
                        buttonAction(action: action, exitCode: exitCode, executeShell: isShellCommand, shouldQuit: true, observedObject: observedData, isCardsMode: true)
                    } else {
                        // Advance to next card
                        _ = observedData.advanceToNextCard()
                    }
                } else if isCardsPreviousButton && cardState.isWizardMode {
                    // Previous button in cards mode - go back (no validation needed)
                    _ = observedData.goToPreviousCard()
                } else {
                    // Normal mode - original behavior
                    buttonAction(action: action, exitCode: exitCode, executeShell: isShellCommand, shouldQuit: shouldQuit, observedObject: observedData)
                }
            }, label: {
                symbolLayout {
                    if !label.isEmpty && (symbolPosition == .bottom) {
                        Text(label)
                            .font(buttonFontSize != nil ? .system(size: buttonFontSize!) : .body)
                            .foregroundStyle(isDisabled ? .secondary : .primary)
                    }
                    if symbolIsVisible {
                        Image(systemName: symbolName)
                            .resizable()
                            .scaledToFit()
                            .symbolRenderingMode(symbolRenderingMode)
                            .frame(height: symbolSize)
                            .foregroundStyle(symbolColour, symbolColour2, symbolColour3)
                            .padding(2)
                            .opacity(isDisabled ? 0.5 : 1)
                    }
                    if !label.isEmpty && (symbolPosition != .bottom) {
                        Text(label)
                            .font(buttonFontSize != nil ? .system(size: buttonFontSize!) : .body)
                            .foregroundStyle(isDisabled ? .secondary : .primary)
                    }
                }
                .frame(minWidth: buttonMinWidth, alignment: .center)
                .frame(maxWidth: isStacked ? .infinity: nil)
                .environment(\.layoutDirection, (symbolPosition == .leading) ? .leftToRight : .rightToLeft)
            })
            .focused($isFocused)
            .keyboardShortcut(keyboardShortcut)
            .controlSize(buttonStyle)
            .disabled(isDisabled)
            .onReceive(timer) { _ in
                if enableOnTimer && isDisabled {
                    isDisabled = false
                }
            }
            .onChange(of: enableOnChangeOf?.wrappedValue ?? false) { _, value in
                isDisabled = value
            }
            .onChange(of: observedData.args.buttonTextSize.value) { _, value in
                buttonFontSize = String(value).floatValue()
            }
            .onAppear {
                symbolProcessing()
                // Only start the 3s timer for buttons that actually use it.
                if enableOnTimer {
                    timerCancellable = timer.connect()
                }
            }
            .onChange(of: needsFocusRefresh) { _, refresh in
                if refresh {
                    isFocused = false
                    DispatchQueue.main.async {
                        isFocused = true
                        needsFocusRefresh = false
                    }
                }
            }
        }
    }
}
