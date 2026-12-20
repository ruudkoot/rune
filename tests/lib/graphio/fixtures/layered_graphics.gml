graph [
  directed 1
  node [
    id 1
    label "Input"
    graphics [
      x 30.0
      y 25.0
      w 48.0
      h 24.0
      type "rectangle"
      fill "#E8F0FE"
    ]
  ]
  node [
    id 2
    label "Process"
    graphics [
      x 130.0
      y 25.0
      w 54.0
      h 24.0
      type "ellipse"
      fill "#E6F4EA"
    ]
  ]
  edge [
    source 1
    target 2
    label "step"
    graphics [
      Line [
        point [ x 54.0 y 25.0 ]
        point [ x 80.0 y 15.0 ]
        point [ x 103.0 y 25.0 ]
      ]
    ]
  ]
]
