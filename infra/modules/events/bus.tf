resource "aws_cloudwatch_event_bus" "training" {
  name = "training-events" # le nom choisi dans les décisions du M3
}