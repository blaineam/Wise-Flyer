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
}
