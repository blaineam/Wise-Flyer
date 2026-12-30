//
//  SceneDelegate.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import Foundation
import UIKit

protocol SceneDelegate {
    func eventStart()
    func eventPlay()
    func eventBirdDeath()
    func eventGameOver(score: Int)
    func rankingsView() -> UIButton
    /// The free levels are flown. The round is held in mid-air until
    /// `Scene.armResume()` or `Scene.landAtLimit()`.
    func eventLevelLimit(score: Int)
}

extension SceneDelegate {
    /// Only the classic game has a limit; Attack, races and iMessage never call this.
    func eventLevelLimit(score: Int) {}
}
