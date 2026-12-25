//
//  System.swift
//  dialog
//
//  Created by Bart Reardon on 10/3/21.
//

import Foundation
import AppKit
import SystemConfiguration
import SwiftUI
import SwiftyJSON

func openSpecifiedURL(urlToOpen: String) {
    // Open the selected URL (no checking is performed)
    writeLog("Opening URL \(urlToOpen)")
    if let url = URL(string: urlToOpen) {
        NSWorkspace.shared.open(url)
    }
}

func shell(_ command: String) -> String {
    writeLog("Running shell command \(command)")
    let task = Process()
    let pipe = Pipe()

    task.standardOutput = pipe
    task.standardError = pipe
    task.arguments = ["-c", command]
    task.executableURL = URL(fileURLWithPath: "/bin/zsh")
    do {
        try task.run()
    } catch {
        writeLog("Failed to run shell command: \(error.localizedDescription)", logLevel: .error)
        return ""
    }

    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    return String(data: data, encoding: .utf8) ?? ""
}

// taken wholesale from DEPNotify because Joel and team and jsut awesome so why re-invent the wheel?
func checkRegexPattern(regexPattern: String, textToValidate: String) -> Bool {
    var returnValue = true
    writeLog("Checking regex")
    do {
        let regex = try NSRegularExpression(pattern: regexPattern)
        let nsString = textToValidate as NSString
        let results = regex.matches(in: textToValidate, range: NSRange(location: 0, length: nsString.length))

        if results.count == 0 {
            returnValue = false
        }

    } catch let error as NSError {
        writeLog("invalid regex: \(error.localizedDescription)")
        returnValue = false
    }

    return  returnValue
}

/// Validates required fields and regex patterns for the current card/dialog
/// - Parameters:
///   - observedObject: The dialog content to validate
///   - beep: Sound an alert for each failure (off when silently checking a page being left)
/// - Returns: A tuple of (isValid, errorMessage) where isValid is true if validation passed
func validateRequiredFields(observedObject: DialogUpdatableContent, beep: Bool = true) -> (isValid: Bool, errorMessage: String) {
    var requiredString = ""
    let conditionValues = controlValues(textFields: userInputState.textFields, state: userInputState)
    var isValid = true
    
    // Validate text fields
    if appArguments.textField.present {
        writeLog("Validating text fields for required and regex")
        
        for index in 0..<(userInputState.textFields.count) {
            let textField = userInputState.textFields[index]
            let textfieldValue = textField.value
            let textfieldTitle = textField.title
            let textfieldRequired = textField.required
            let textfieldValidation = textField.confirm
            let textFieldValidationValue = textField.validationValue
            userInputState.textFields[index].requiredTextfieldHighlight = Color.clear
            if !ControlCondition.isActive(enabledIf: textField.enabledIf, visibleIf: textField.visibleIf, values: conditionValues) { continue }
            
            if textfieldRequired && textfieldValue == "" {
                if beep { NSSound.beep() }
                requiredString += "  - \"\(textfieldTitle)\" \("is required".localized)<br>"
                userInputState.textFields[index].requiredTextfieldHighlight = Color.red
                isValid = false
                writeLog("Required text field \(textfieldTitle) has no value")
            } else if !(textfieldValue.isEmpty)
                        && !(textField.regex.isEmpty)
                        && !checkRegexPattern(regexPattern: textField.regex, textToValidate: textfieldValue) {
                if beep { NSSound.beep() }
                userInputState.textFields[index].requiredTextfieldHighlight = Color.green
                requiredString += "  - "+(textField.regexError)+"<br>"
                isValid = false
                writeLog("Textfield \(textfieldTitle) value \(textfieldValue) does not meet regex requirements \(String(describing: textField.regex))")
            } else if textfieldValidation && textFieldValidationValue != textfieldValue {
                if beep { NSSound.beep() }
                requiredString += "  - \"\(textfieldTitle)\" \("confirmation failed  <br>values do not match".localized)<br>"
                userInputState.textFields[index].requiredTextfieldHighlight = Color.red
                isValid = false
                writeLog("Text field \(textfieldTitle) confirmation failed")
            }
        }
    }
    
    // Validate dropdown/select items
    if observedObject.args.dropdownValues.present {
        writeLog("Validating select items for required")
        
        for index in 0..<(userInputState.dropdownItems.count) {
            let dropdownItem = userInputState.dropdownItems[index]
            let dropdownItemSelectedValue = dropdownItem.selectedValue
            let dropdownItemRequired = dropdownItem.required
            userInputState.dropdownItems[index].requiredfieldHighlight = Color.clear
            if !ControlCondition.isActive(enabledIf: dropdownItem.enabledIf, visibleIf: dropdownItem.visibleIf, values: conditionValues) { continue }
            
            if dropdownItemRequired && dropdownItemSelectedValue == "" {
                if beep { NSSound.beep() }
                requiredString += "  - \"\(dropdownItem.title)\" \("is required".localized)<br>"
                userInputState.dropdownItems[index].requiredfieldHighlight = Color.red
                isValid = false
                writeLog("Required select item \(dropdownItem.title) has no value")
            }
        }
    }
    
    return (isValid, requiredString.replacingOccurrences(of: "<br>", with: "\n"))
}

/// Executes the onAdvance callback command with card input as JSON on stdin
/// - Parameters:
///   - command: The shell command to execute
///   - cardIndex: The current card index
///   - cardId: The current card ID (from JSON config, if specified)
///   - input: The user input from the current card
/// - Returns: A tuple of (success, errorMessage) where success is true if callback returned 0
func executeOnAdvanceCallback(command: String, cardIndex: Int, cardId: String?, input: [String: Any]) -> (success: Bool, errorMessage: String) {
    writeLog("Executing onAdvance callback: \(command)")
    
    // Build JSON payload
    var payload: [String: Any] = [
        "cardIndex": cardIndex,
        "input": input
    ]
    if let cardId = cardId {
        payload["cardId"] = cardId
    }
    
    // Convert to JSON string
    guard let jsonData = try? JSONSerialization.data(withJSONObject: payload, options: []),
          let jsonString = String(data: jsonData, encoding: .utf8) else {
        writeLog("Failed to serialize callback payload to JSON", logLevel: .error)
        return (false, "Internal error: failed to serialize callback data")
    }
    
    writeLog("Callback JSON payload: \(jsonString)", logLevel: .debug)
    
    let task = Process()
    let inputPipe = Pipe()
    let outputPipe = Pipe()
    let errorPipe = Pipe()
    
    task.standardInput = inputPipe
    task.standardOutput = outputPipe
    task.standardError = errorPipe
    task.arguments = ["-c", command]
    task.executableURL = URL(fileURLWithPath: "/bin/zsh")

    do {
        try task.run()

        // Write JSON to stdin
        inputPipe.fileHandleForWriting.write(jsonString.data(using: .utf8)!)
        inputPipe.fileHandleForWriting.closeFile()
        
        task.waitUntilExit()
        
        let exitCode = task.terminationStatus
        writeLog("onAdvance callback exited with code: \(exitCode)")
        
        if exitCode == 0 {
            return (true, "")
        } else {
            // Read stderr for error message
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            var errorMessage = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            
            // If no error message, read stdout
            if errorMessage.isEmpty {
                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                errorMessage = String(data: outputData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            
            // Default error message if none provided
            if errorMessage.isEmpty {
                errorMessage = "Callback command returned non-zero exit code (\(exitCode))"
            }
            
            writeLog("onAdvance callback failed: \(errorMessage)", logLevel: .error)
            return (false, errorMessage)
        }
    } catch {
        writeLog("Failed to execute onAdvance callback: \(error.localizedDescription)", logLevel: .error)
        return (false, "Failed to execute callback: \(error.localizedDescription)")
    }
}

/// What button 1 runs: --button1shellaction wins over --button1action, as in the return key handler.
func button1Action(_ args: CommandLineArguments) -> (action: String, isShell: Bool) {
    if args.button1ShellActionOption.present {
        return (args.button1ShellActionOption.value, true)
    }
    return (args.button1ActionOption.present ? args.button1ActionOption.value : "", false)
}

func buttonAction(action: String, exitCode: Int32, executeShell: Bool, shouldQuit: Bool = true, observedObject: DialogUpdatableContent, isCardsMode: Bool = false) {
    // button1 / button2 can't dismiss the dialog while page button actions are still running.
    // (Every other way of quitting is a force quit and kills them.)
    if shouldQuit && (exitCode == 0 || exitCode == 2) && observedObject.blockDismissalWhileButtonActionsRun() {
        return
    }
    writeLog("processing button action \(action)")
    if action != "" {
        if executeShell {
            print(shell(action))
        } else {
            openSpecifiedURL(urlToOpen: action)
        }
    }
    if shouldQuit {
        // In cards mode, store final card input before quitting
        if isCardsMode && cardState.isCardsMode {
            cardState.storeCurrentCardInput(observedObject.collectCurrentUserInput())
        }
        quitDialog(exitCode: exitCode, observedObject: observedObject)
    }
}

func printVersionString() {
    //what it says on the tin
    print(getVersionString())
}

func quitDialog(exitCode: Int32, exitMessage: String? = "", observedObject: DialogUpdatableContent? = nil) {
    writeLog("About to quit with exit code \(exitCode)")
    // Anything still running from a page button is killed as we go
    ButtonActionRunner.shared.killAll()
    if exitMessage != "" {
        print("\(exitMessage!)")
    }

    // force quit
    if exitCode == 255 {
        exit(0)
    }

    // only print if exit code is 0
    if exitCode == appDefaults.exit0.code || appArguments.alwaysReturnUserInput.present {

        // build json using SwiftyJSON
        var json = JSON()

        //build output array
        var outputArray: Array = [String]()
        var dontQuit = false
        var requiredString = ""
        let conditionValues = controlValues(textFields: userInputState.textFields, state: userInputState)

        if appArguments.textField.present {
            writeLog("Textfield present - checking requirements are met")
            // check to see if fields marked as required have content before allowing the app to exit
            // if there is an empty field, update the highlight colour

            for index in 0..<(userInputState.textFields.count) {
                //check for required fields
                let textField = userInputState.textFields[index]
                let textfieldValue = textField.value
                var textfieldName = textField.name
                let textfieldTitle = textField.title
                let textfieldRequired = textField.required
                let textfieldValidation = textField.confirm
                let textFieldValidationValue = textField.validationValue
                userInputState.textFields[index].requiredTextfieldHighlight = Color.clear

                if textfieldName.isEmpty {
                    textfieldName = textfieldTitle
                }

                // required / regex checks only apply to fields the user can reach
                if exitCode == 0 && ControlCondition.isActive(enabledIf: textField.enabledIf, visibleIf: textField.visibleIf, values: conditionValues) {
                    if textfieldRequired && textfieldValue == "" { // && userInputState.textFields[index].regex.isEmpty {
                        NSSound.beep()
                        requiredString += "  - \"\(textfieldTitle)\" \("is required".localized)<br>"
                        userInputState.textFields[index].requiredTextfieldHighlight = Color.red
                        dontQuit = true
                        writeLog("Required text field \(textfieldName) has no value")

                        //check for regex requirements
                    } else if !(textfieldValue.isEmpty)
                                && !(textField.regex.isEmpty)
                                && !checkRegexPattern(regexPattern: textField.regex, textToValidate: textfieldValue) {
                        NSSound.beep()
                        userInputState.textFields[index].requiredTextfieldHighlight = Color.green
                        requiredString += "  - "+(textField.regexError)+"<br>"
                        dontQuit = true
                        writeLog("Textfield \(textfieldTitle) value \(textfieldValue) does not meet regex requirements \(String(describing: textField.regex))")
                    } else if textfieldValidation && textFieldValidationValue != textfieldValue {
                        NSSound.beep()
                        requiredString += "  - \"\(textfieldTitle)\" \("confirmation failed  <br>values do not match".localized)<br>"
                        userInputState.textFields[index].requiredTextfieldHighlight = Color.red
                        dontQuit = true
                        writeLog("Text field \(textfieldName) confirmation failed")
                    }
                }

                outputArray.append("\(textfieldName) : \(textfieldValue)")
                json[textfieldName].string = textfieldValue
            }
        }

        if appArguments.dropdownValues.present {
            writeLog("Select items present - checking requirements are met")
            if userInputState.dropdownItems.count == 1 {
                let selectedValue = userInputState.dropdownItems[0].selectedValue
                let selectedIndex = userInputState.dropdownItems[0].values

                outputArray.append("\"SelectedOption\" : \"\(selectedValue)\"")
                json["SelectedOption"].string = selectedValue
                outputArray.append("\"SelectedIndex\" : \(selectedIndex.firstIndex(of: (selectedValue)) ?? -1)")
                json["SelectedIndex"].int = selectedIndex.firstIndex(of: selectedValue) ?? -1
            }
            // check to see if fields marked as required have content before allowing the app to exit
            // if there is an empty field, update the highlight colour
            for index in 0..<(userInputState.dropdownItems.count) {
                let dropdownItem = userInputState.dropdownItems[index]
                let dropdownItemValues = dropdownItem.values
                let dropdownItemSelectedValue = dropdownItem.selectedValue
                // let dropdownItemTitle = dropdownItem.title
                var dropdownItemName = dropdownItem.name
                let dropdownItemRequired = dropdownItem.required
                userInputState.dropdownItems[index].requiredfieldHighlight = Color.clear

                if dropdownItemName.isEmpty {
                    dropdownItemName = dropdownItem.title
                }

                if exitCode == 0 && dropdownItemRequired && dropdownItemSelectedValue == ""
                    && ControlCondition.isActive(enabledIf: dropdownItem.enabledIf, visibleIf: dropdownItem.visibleIf, values: conditionValues) {
                    NSSound.beep()
                    requiredString += "  - \"\(dropdownItem.title)\" \("is required".localized)<br>"
                    userInputState.dropdownItems[index].requiredfieldHighlight = Color.red
                    dontQuit = true
                    writeLog("Required select item \(dropdownItem.title) has no value")
                } else {
                    outputArray.append("\"\(dropdownItemName)\" : \"\(dropdownItemSelectedValue)\"")
                    outputArray.append("\"\(dropdownItemName)\" index : \"\(dropdownItemValues.firstIndex(of: dropdownItemSelectedValue) ?? -1)\"")
                    json[dropdownItemName] = ["selectedValue": dropdownItemSelectedValue, "selectedIndex": dropdownItemValues.firstIndex(of: dropdownItemSelectedValue) ?? -1]
                }
            }
        }
        
        if appArguments.listSelectionEnabled.present {
            for item in userInputState.listItems {
                outputArray.append("\"\(item.title)\" : \"\(item.selected)\"")
                json[item.title].bool = item.selected
            }
        }

        if dontQuit {
            writeLog("Requirements were not met. Dialog will not quit at this time")
            observedObject?.sheetErrorMessage = requiredString.replacingOccurrences(of: "<br>", with: "\n")
            observedObject?.showSheet = true
            return
        }

        if appArguments.checkbox.present {
            for index in 0..<(userInputState.checkBoxes.count) {
                let checkBox = userInputState.checkBoxes[index]
                var checkboxName = checkBox.name
                if checkboxName.isEmpty {
                    checkboxName = checkBox.label
                }
                outputArray.append("\"\(checkboxName)\" : \"\(checkBox.checked)\"")
                json[checkboxName].boolValue = checkBox.checked
            }
        }

        // page buttons: clicked state / exit code, selected value, chosen colour
        for entry in buttonOutputEntries(userInputState.buttonRows) {
            outputArray.append(contentsOf: entry.lines)
            json[entry.key] = JSON(entry.value)
        }

        // sliders and steppers: the chosen number
        for entry in numberOutputEntries(userInputState.numberInputs) {
            outputArray.append(entry.line)
            json[entry.key] = JSON(entry.value)
        }

        // print the output
        if cardState.isCardsMode {
            // Cards mode: output all accumulated input from all cards
            writeLog("Cards mode: outputting accumulated input from \(cardState.totalCards) cards")
            
            if appArguments.jsonOutPut.present {
                // JSON output for cards mode - include current card's input plus accumulated
                var cardsJson = JSON()
                let allInput = cardState.getAllAccumulatedInput()
                
                // Add all accumulated input to the JSON
                for (key, value) in allInput {
                    if let dictValue = value as? [String: Any] {
                        cardsJson[key] = JSON(dictValue)
                    } else if let boolValue = value as? Bool {
                        cardsJson[key].bool = boolValue
                    } else if let stringValue = value as? String {
                        cardsJson[key].string = stringValue
                    } else {
                        cardsJson[key] = JSON(value)
                    }
                }
                
                // Merge current card's json output
                for (key, value) in json {
                    cardsJson[key] = value
                }
                
                print(cardsJson)
            } else {
                // Plain text output for cards mode
                let allInput = cardState.getAllAccumulatedInput()
                for (key, value) in allInput {
                    if let dictValue = value as? [String: Any] {
                        if let selectedValue = dictValue["selectedValue"] {
                            print("\"\(key)\" : \"\(selectedValue)\"")
                        }
                        if let selectedIndex = dictValue["selectedIndex"] {
                            print("\"\(key)\" index : \"\(selectedIndex)\"")
                        }
                    } else {
                        print("\"\(key)\" : \"\(value)\"")
                    }
                }
                // Also print current card's output
                for index in 0..<outputArray.count {
                    print(outputArray[index])
                }
            }
        } else {
            // Normal mode: original output behavior
            if appArguments.jsonOutPut.present {
                print(json)
            } else {
                for index in 0..<outputArray.count {
                    print(outputArray[index])
                }
            }
        }
    }
    if appArguments.hideOtherApps.present {
        NSApp.unhideAllApplications(nil)
    }
    
    // Reset card state on exit
    cardState.reset()
    
    exit(exitCode)
}

func isDNDEnabled() -> Bool {
    // check for DND and return true if it is on

    let processInfo = ProcessInfo.processInfo
    let bigSur = OperatingSystemVersion(majorVersion: 11, minorVersion: 0, patchVersion: 0)
    let monterey = OperatingSystemVersion(majorVersion: 12, minorVersion: 0, patchVersion: 0)

    guard processInfo.isOperatingSystemAtLeast(bigSur) else {
        return false
    }

    if processInfo.isOperatingSystemAtLeast(monterey) {

        let suite = UserDefaults(suiteName: "com.apple.controlcenter")

        return suite?.bool(forKey: "NSStatusItem Visible FocusModes") ?? false

    } else if processInfo.isOperatingSystemAtLeast(bigSur) {

        let suite = UserDefaults(suiteName: "com.apple.controlcenter")

        return suite?.bool(forKey: "NSStatusItem Visible DoNotDisturb") ?? false

    }
    return false
}

func getVideoStreamingURLFromID(videoid: String, autoplay: Bool = false) -> String {
    var fullURL: String = videoid
    switch videoid.components(separatedBy: "=").first!.lowercased() {
    case "youtubeid":
        writeLog("Youtube ID detected")
        let youTubeID = videoid.replacingOccurrences(of: "youtubeid=", with: "")
        // Use youtube-nocookie.com for better embed compatibility
        // Include enablejsapi and playsinline for proper WKWebView support
        var params = "enablejsapi=1&playsinline=1&rel=0"
        if autoplay {
            params += "&autoplay=1&mute=1"  // Autoplay requires mute
        }
        let youtubeURL = "https://www.youtube-nocookie.com/embed/\(youTubeID)?\(params)"
        fullURL = youtubeURL
    case "vimeoid":
        let vimeoID = videoid.replacingOccurrences(of: "vimeoid=", with: "")
        let vimeoURL = "https://player.vimeo.com/video/\(vimeoID)\(vimeoID.contains("?") ? "&" : "?")autoplay=\(autoplay ? 1 : 0)&controls=\(autoplay ? 0 : 1)"
        fullURL = vimeoURL
    default:
        break
    }
    writeLog("video url is \(fullURL)")
    return fullURL
}

func getModificationDateOf(_ fileURL: URL) -> Date {
    // Fall back to "now" when the attributes can't be read, so callers that use
    // this for a launch-time comparison default to processing rather than skipping.
    var theDate: Date = Date.now
    do {
        let attr = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        if let modificationDate = attr[FileAttributeKey.modificationDate] as? Date {
            theDate = modificationDate
        } else {
            writeLog("No modification date available for \(fileURL.path); using current time", logLevel: .debug)
        }
    } catch {
        writeLog("Failed to read modification date of \(fileURL.path): \(error.localizedDescription)", logLevel: .error)
    }
    return theDate
}

func getEnvironmentVars() -> [String: String] {
    var systemInfo: [String: String] = [
        "computername": Host.current().localizedName ?? "Mac",
        "computermodel": marketingModel,
        "serialnumber": deviceSerialNumber,
        "username": consoleUserInfo.username,
        "userfullname": NSFullUserName(),
        "osversion": ProcessInfo.processInfo.osVersionString,
        "osname": ProcessInfo.processInfo.osName
    ]

    let env = ProcessInfo.processInfo.environment
    for (key, value) in env {
        systemInfo[key] = value
    }
    return systemInfo
}

func captureQuitKey(keyValue: String) {
    // capture command+quitKey for quit
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
        switch event.modifierFlags.intersection(.deviceIndependentFlagsMask) {
        case [.command] where "wnm".contains(event.characters ?? ""):
            writeLog("Detected cmd+w or cmd+n or cmd+m")
            return nil
        case [.command] where event.characters == "q", [.command, .capsLock] where event.characters == "q":
            writeLog("Detected cmd+q")
            if keyValue != "q" {
                writeLog("cmd+q is disabled")
                return nil
            } else {
                quitDialog(exitCode: 10)
            }
        case [.command] where event.characters == keyValue, [.command, .shift] where event.characters == keyValue.lowercased():
            writeLog("detected cmd+\(keyValue)")
            quitDialog(exitCode: 10)
        default:
            return event
        }
        return event
    }
}

class BackgroundTimer {
    private let queue = DispatchQueue(label: "background.timer.queue")

    func startTimer(duration: TimeInterval, completion: @escaping () -> Void) {
        queue.asyncAfter(deadline: .now() + duration) {
            completion()
        }
    }
}

var dialogIsAuthorised: Bool {
    // Check if an auth key is present and verify
    if !dialogAuthorisationKey().isEmpty && CommandLine.arguments.count > 2 {
        writeLog("Auth key is required", logLevel: .debug)
        var authKey: String = ""
        if !appArguments.authkey.value.isEmpty {
            writeLog("Using key value", logLevel: .debug)
            authKey = appArguments.authkey.value
        } else if let environmentAuthKey = ProcessInfo.processInfo.environment["DIALOG_AUTH_KEY"] {
            writeLog("Using environment key value", logLevel: .debug)
            authKey = environmentAuthKey
        }
        return checkAuthorisationKey(key: authKey.sha256Hash)
    }
    return true
}

func getModelIdentifier() -> String? {
    var size: Int = 0
    sysctlbyname("hw.model", nil, &size, nil, 0)
    var model = [CChar](repeating: 0, count: size)
    let result = sysctlbyname("hw.model", &model, &size, nil, 0)
    if result == 0 {
        return String(cString: model)
    }
    return nil
}

var isLaptop: Bool {
    guard let modelIdentifier = getModelIdentifier() else {
        return false // default to desktop if unknown
    }

    // MacBook model identifiers typically start with "MacBook"
    return modelIdentifier.hasPrefix("MacBook")
}

func activateDialog(_ dontActivete: Bool = false) {
    if dontActivete {
        return
    }
    DispatchQueue.main.async {
        // Activate the application more aggressively
        NSApplication.shared.activate(ignoringOtherApps: true)

        // Also try to bring the window to front if it exists
        if let window = NSApplication.shared.windows.first {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }
}

func hideAllApps(_ hideApps: Bool = false) {
    if !hideApps {
        return
    }
    
    NSApp.hideOtherApplications(nil)
    
    // Get parent process ID
    let parentPID = getppid()
    
    // Find and hide the parent application
    let runningApps = NSWorkspace.shared.runningApplications
    if let parentApp = runningApps.first(where: {
        $0.processIdentifier == parentPID
    }) {
        parentApp.hide()
    }
}
