// Runs a compiled Core ML model the way the app will (docs/plans/analyzer.md, 3.5): MLModel(contentsOf:) with
// computeUnits .cpuOnly, one named input array in, one named output array out. Used by export.sh and the export
// test to hold Core ML's outputs to the Python model's.
//
//   xcrun swift Tools/analysis-train/check_model.swift MODEL.mlmodelc INPUT_NAME OUTPUT_NAME inputs.json outputs.json
//
// inputs.json is an array of rows (arrays of numbers); outputs.json gets one array of numbers a row. The model's
// metadata (analyzerVersion and the rest of its user-defined keys) is printed to stdout.
import CoreML
import Foundation

let args = CommandLine.arguments
guard args.count == 6 else {
    FileHandle.standardError.write(Data("usage: check_model.swift MODEL.mlmodelc INPUT OUTPUT inputs.json outputs.json\n".utf8))
    exit(2)
}
let config = MLModelConfiguration()
config.computeUnits = .cpuOnly
let model = try MLModel(contentsOf: URL(fileURLWithPath: args[1]), configuration: config)
let metadata = model.modelDescription.metadata[.creatorDefinedKey] as? [String: String] ?? [:]
for (key, value) in metadata.sorted(by: { $0.key < $1.key }) { print("\(key)=\(value)") }

let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[4]))) as! [[Double]]
var outputs: [[Double]] = []
for row in rows {
    let array = try MLMultiArray(shape: [NSNumber(value: row.count)], dataType: .float32)
    for (i, v) in row.enumerated() { array[i] = NSNumber(value: v) }
    let input = try MLDictionaryFeatureProvider(dictionary: [args[2]: MLFeatureValue(multiArray: array)])
    let result = try model.prediction(from: input)
    guard let out = result.featureValue(for: args[3])?.multiArrayValue else {
        FileHandle.standardError.write(Data("no output named \(args[3])\n".utf8))
        exit(1)
    }
    outputs.append((0..<out.count).map { out[$0].doubleValue })
}
try JSONSerialization.data(withJSONObject: outputs).write(to: URL(fileURLWithPath: args[5]))
print("rows=\(outputs.count)")
