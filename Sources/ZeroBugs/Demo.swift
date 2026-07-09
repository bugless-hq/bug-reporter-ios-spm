//
//  Demo.swift
//  ZeroBugs
//
//  Created by Artem Misesin on 25/7/25.
//

import SwiftUI

struct DemoView: View {

  var body: some View {
    VStack {
      Spacer()
    }
    .task {
      ZeroBugsReporter.presentBugReportForm(completion: nil)
    }
  }

}

#Preview {
  DemoView()
}
