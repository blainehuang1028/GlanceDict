import Foundation

// Let macOS encode the actual removable volume attributes and bookmark format.
let background = URL(fileURLWithPath: CommandLine.arguments[1])
let bookmark = try background.bookmarkData(options: [], includingResourceValuesForKeys: nil,
                                         relativeTo: nil)
FileHandle.standardOutput.write(bookmark)
